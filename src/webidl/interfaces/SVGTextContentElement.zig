//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGTextContentElementImpl = @import("impls").SVGTextContentElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGGraphicsElement = @import("interfaces").SVGGraphicsElement;
const DOMStringMap = @import("interfaces").DOMStringMap;
const CSSOMString = @import("typedefs").CSSOMString;
const HTMLCollection = @import("interfaces").HTMLCollection;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const ViewTransitionUpdateCallbackOrStartViewTransitionOptions = @import("typedefs").ViewTransitionUpdateCallbackOrStartViewTransitionOptions;
const GeometryNode = @import("typedefs").GeometryNode;
const NamedNodeMap = @import("interfaces").NamedNodeMap;
const USVString = @import("typedefs").USVString;
const Element = @import("interfaces").Element;
const CheckVisibilityOptions = @import("dictionaries").CheckVisibilityOptions;
const BoxQuadOptions = @import("dictionaries").BoxQuadOptions;
const FocusableAreasOption = @import("dictionaries").FocusableAreasOption;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const SVGRect = @import("interfaces").SVGRect;
const EventListener = @import("interfaces").EventListener;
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
const SVGPoint = @import("interfaces").SVGPoint;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const SVGAnimatedEnumeration = @import("interfaces").SVGAnimatedEnumeration;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const SVGMatrix = @import("interfaces").SVGMatrix;
const ScrollResult = @import("dictionaries").ScrollResult;
const DOMRect = @import("interfaces").DOMRect;
const ViewTransition = @import("interfaces").ViewTransition;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const SVGAnimatedString = @import("interfaces").SVGAnimatedString;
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

pub const SVGTextContentElement = struct {
    pub const Meta = struct {
        pub const name = "SVGTextContentElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = SVGGraphicsElement.State;
        pub const ParentInterface = SVGGraphicsElement;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGTextContentElement", implemented, .{
            .{ "textLength", "get_textLength", null },
            .{ "lengthAdjust", "get_lengthAdjust", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "textLength",
            "lengthAdjust",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getNumberOfChars", "call_getNumberOfChars", 0 },
            .{ "getComputedTextLength", "call_getComputedTextLength", 0 },
            .{ "getSubStringLength", "call_getSubStringLength", 2 },
            .{ "getStartPositionOfChar", "call_getStartPositionOfChar", 1 },
            .{ "getEndPositionOfChar", "call_getEndPositionOfChar", 1 },
            .{ "getExtentOfChar", "call_getExtentOfChar", 1 },
            .{ "getRotationOfChar", "call_getRotationOfChar", 1 },
            .{ "getCharNumAtPosition", "call_getCharNumAtPosition", 0 },
            .{ "selectSubString", "call_selectSubString", 2 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "LENGTHADJUST_UNKNOWN", "get_LENGTHADJUST_UNKNOWN" },
            .{ "LENGTHADJUST_SPACING", "get_LENGTHADJUST_SPACING" },
            .{ "LENGTHADJUST_SPACINGANDGLYPHS", "get_LENGTHADJUST_SPACINGANDGLYPHS" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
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
        pub const eager_properties = webidl.exposure.attributes("SVGTextContentElement", implemented, .{
            .{ "textLength", "get_textLength", null },
            .{ "lengthAdjust", "get_lengthAdjust", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGTextContentElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_textLength: ?*runtime.Instance = null,
            cached_lengthAdjust: ?*runtime.Instance = null,
            _internal: ?*SVGTextContentElementImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short LENGTHADJUST_UNKNOWN = 0;
    pub fn get_LENGTHADJUST_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short LENGTHADJUST_SPACING = 1;
    pub fn get_LENGTHADJUST_SPACING() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short LENGTHADJUST_SPACINGANDGLYPHS = 2;
    pub fn get_LENGTHADJUST_SPACINGANDGLYPHS() u16 {
        return 2;
    }

    const delegates = .{
        .get_LENGTHADJUST_SPACING = &get_LENGTHADJUST_SPACING,
        .get_LENGTHADJUST_SPACINGANDGLYPHS = &get_LENGTHADJUST_SPACINGANDGLYPHS,
        .get_LENGTHADJUST_UNKNOWN = &get_LENGTHADJUST_UNKNOWN,
        .get_lengthAdjust = if (implemented.get_lengthAdjust) &get_lengthAdjust else null,
        .get_textLength = if (implemented.get_textLength) &get_textLength else null,

        .call_getCharNumAtPosition = if (implemented.call_getCharNumAtPosition) &call_getCharNumAtPosition else null,
        .call_getComputedTextLength = if (implemented.call_getComputedTextLength) &call_getComputedTextLength else null,
        .call_getEndPositionOfChar = if (implemented.call_getEndPositionOfChar) &call_getEndPositionOfChar else null,
        .call_getExtentOfChar = if (implemented.call_getExtentOfChar) &call_getExtentOfChar else null,
        .call_getNumberOfChars = if (implemented.call_getNumberOfChars) &call_getNumberOfChars else null,
        .call_getRotationOfChar = if (implemented.call_getRotationOfChar) &call_getRotationOfChar else null,
        .call_getStartPositionOfChar = if (implemented.call_getStartPositionOfChar) &call_getStartPositionOfChar else null,
        .call_getSubStringLength = if (implemented.call_getSubStringLength) &call_getSubStringLength else null,
        .call_selectSubString = if (implemented.call_selectSubString) &call_selectSubString else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGTextContentElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGTextContentElementImpl, "init") and @hasDecl(SVGTextContentElementImpl, "initOwn")) @compileError("SVGTextContentElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGTextContentElementImpl, "init")) return SVGTextContentElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGTextContentElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGTextContentElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGTextContentElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGTextContentElementImpl, "construction_args")) {
            inline for (SVGTextContentElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGTextContentElementImpl, "deinit") and @hasDecl(SVGTextContentElementImpl, "deinitOwn")) @compileError("SVGTextContentElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGTextContentElementImpl, "deinit")) return SVGTextContentElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGTextContentElementImpl, "deinitOwn")) SVGTextContentElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGTextContentElement")) {
            if (comptime @hasDecl(impls.SVGTextContentElement, "installHooks")) impls.SVGTextContentElement.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_textLength(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_textLength) @compileError("SVGTextContentElementImpl declares no get_textLength: SVGTextContentElement.textLength is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_textLength) |cached| {
            return cached;
        }
        const value = try SVGTextContentElementImpl.get_textLength(instance);
        try @import("dom").same_object_cache.made(instance, value, "textLength", .per_miss);
        state.own.cached_textLength = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_lengthAdjust(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_lengthAdjust) @compileError("SVGTextContentElementImpl declares no get_lengthAdjust: SVGTextContentElement.lengthAdjust is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_lengthAdjust) |cached| {
            return cached;
        }
        const value = try SVGTextContentElementImpl.get_lengthAdjust(instance);
        try @import("dom").same_object_cache.made(instance, value, "lengthAdjust", .per_miss);
        state.own.cached_lengthAdjust = value;
        return value;
    }

    pub fn call_getComputedTextLength(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.call_getComputedTextLength) @compileError("SVGTextContentElementImpl declares no call_getComputedTextLength: SVGTextContentElement.getComputedTextLength is not implemented");
        return try SVGTextContentElementImpl.call_getComputedTextLength(instance);
    }

    pub fn call_getCharNumAtPosition(instance: *runtime.Instance, point: webidl.Opt(DOMPointInit)) anyerror!i32 {
        if (comptime !implemented.call_getCharNumAtPosition) @compileError("SVGTextContentElementImpl declares no call_getCharNumAtPosition: SVGTextContentElement.getCharNumAtPosition is not implemented");

        return try SVGTextContentElementImpl.call_getCharNumAtPosition(instance, point);
    }

    pub fn call_getEndPositionOfChar(instance: *runtime.Instance, charnum: u32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getEndPositionOfChar) @compileError("SVGTextContentElementImpl declares no call_getEndPositionOfChar: SVGTextContentElement.getEndPositionOfChar is not implemented");

        return try SVGTextContentElementImpl.call_getEndPositionOfChar(instance, charnum);
    }

    pub fn call_getExtentOfChar(instance: *runtime.Instance, charnum: u32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getExtentOfChar) @compileError("SVGTextContentElementImpl declares no call_getExtentOfChar: SVGTextContentElement.getExtentOfChar is not implemented");

        return try SVGTextContentElementImpl.call_getExtentOfChar(instance, charnum);
    }

    pub fn call_getNumberOfChars(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.call_getNumberOfChars) @compileError("SVGTextContentElementImpl declares no call_getNumberOfChars: SVGTextContentElement.getNumberOfChars is not implemented");
        return try SVGTextContentElementImpl.call_getNumberOfChars(instance);
    }

    pub fn call_getSubStringLength(instance: *runtime.Instance, charnum: u32, nchars: u32) anyerror!f32 {
        if (comptime !implemented.call_getSubStringLength) @compileError("SVGTextContentElementImpl declares no call_getSubStringLength: SVGTextContentElement.getSubStringLength is not implemented");

        return try SVGTextContentElementImpl.call_getSubStringLength(instance, charnum, nchars);
    }

    pub fn call_getRotationOfChar(instance: *runtime.Instance, charnum: u32) anyerror!f32 {
        if (comptime !implemented.call_getRotationOfChar) @compileError("SVGTextContentElementImpl declares no call_getRotationOfChar: SVGTextContentElement.getRotationOfChar is not implemented");

        return try SVGTextContentElementImpl.call_getRotationOfChar(instance, charnum);
    }

    pub fn call_getStartPositionOfChar(instance: *runtime.Instance, charnum: u32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getStartPositionOfChar) @compileError("SVGTextContentElementImpl declares no call_getStartPositionOfChar: SVGTextContentElement.getStartPositionOfChar is not implemented");

        return try SVGTextContentElementImpl.call_getStartPositionOfChar(instance, charnum);
    }

    pub fn call_selectSubString(instance: *runtime.Instance, charnum: u32, nchars: u32) anyerror!void {
        if (comptime !implemented.call_selectSubString) @compileError("SVGTextContentElementImpl declares no call_selectSubString: SVGTextContentElement.selectSubString is not implemented");

        return try SVGTextContentElementImpl.call_selectSubString(instance, charnum, nchars);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_textLength = @hasDecl(SVGTextContentElementImpl, "get_textLength"),
        .get_lengthAdjust = @hasDecl(SVGTextContentElementImpl, "get_lengthAdjust"),
        .call_getComputedTextLength = false, // SVGTextContentElementImpl.call_getComputedTextLength is a NotImplemented stub
        .call_getCharNumAtPosition = false, // SVGTextContentElementImpl.call_getCharNumAtPosition is a NotImplemented stub
        .call_getEndPositionOfChar = false, // SVGTextContentElementImpl.call_getEndPositionOfChar is a NotImplemented stub
        .call_getExtentOfChar = false, // SVGTextContentElementImpl.call_getExtentOfChar is a NotImplemented stub
        .call_getNumberOfChars = false, // SVGTextContentElementImpl.call_getNumberOfChars is a NotImplemented stub
        .call_getSubStringLength = false, // SVGTextContentElementImpl.call_getSubStringLength is a NotImplemented stub
        .call_getRotationOfChar = false, // SVGTextContentElementImpl.call_getRotationOfChar is a NotImplemented stub
        .call_getStartPositionOfChar = false, // SVGTextContentElementImpl.call_getStartPositionOfChar is a NotImplemented stub
        .call_selectSubString = false, // SVGTextContentElementImpl.call_selectSubString is a NotImplemented stub
    };
};
