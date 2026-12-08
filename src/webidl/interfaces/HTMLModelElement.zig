//! Generated from: model-element.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLModelElementImpl = @import("impls").HTMLModelElement;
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
const DOMMatrixReadOnly = @import("interfaces").DOMMatrixReadOnly;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListener = @import("interfaces").EventListener;
const BooleanOrUnrestrictedDoubleOrDOMString = @import("typedefs").BooleanOrUnrestrictedDoubleOrDOMString;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const ShowPopoverOptions = @import("dictionaries").ShowPopoverOptions;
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
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const ScrollResult = @import("dictionaries").ScrollResult;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const EditContext = @import("interfaces").EditContext;
const DOMPointReadOnly = @import("interfaces").DOMPointReadOnly;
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

pub const HTMLModelElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLModelElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLModelElement", implemented, .{
            .{ "ready", "get_ready", null },
            .{ "boundingBoxCenter", "get_boundingBoxCenter", null },
            .{ "boundingBoxExtents", "get_boundingBoxExtents", null },
            .{ "entityTransform", "get_entityTransform", "set_entityTransform" },
            .{ "environmentMap", "get_environmentMap", "set_environmentMap" },
            .{ "environmentMapReady", "get_environmentMapReady", null },
            .{ "stageMode", "get_stageMode", "set_stageMode" },
        });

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
            "click",
            "attachInternals",
            "showPopover",
            "hidePopover",
            "togglePopover",
            "focus",
            "blur",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HTMLModelElement", implemented, .{
            .{ "ready", "get_ready", null },
            .{ "boundingBoxCenter", "get_boundingBoxCenter", null },
            .{ "boundingBoxExtents", "get_boundingBoxExtents", null },
            .{ "entityTransform", "get_entityTransform", "set_entityTransform" },
            .{ "environmentMap", "get_environmentMap", "set_environmentMap" },
            .{ "environmentMapReady", "get_environmentMapReady", null },
            .{ "stageMode", "get_stageMode", "set_stageMode" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLModelElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HTMLModelElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_boundingBoxCenter = if (implemented.get_boundingBoxCenter) &get_boundingBoxCenter else null,
        .get_boundingBoxExtents = if (implemented.get_boundingBoxExtents) &get_boundingBoxExtents else null,
        .get_entityTransform = if (implemented.get_entityTransform) &get_entityTransform else null,
        .get_environmentMap = if (implemented.get_environmentMap) &get_environmentMap else null,
        .get_environmentMapReady = if (implemented.get_environmentMapReady) &get_environmentMapReady else null,
        .get_ready = if (implemented.get_ready) &get_ready else null,
        .get_stageMode = if (implemented.get_stageMode) &get_stageMode else null,

        .set_entityTransform = if (implemented.set_entityTransform) &set_entityTransform else null,
        .set_environmentMap = if (implemented.set_environmentMap) &set_environmentMap else null,
        .set_stageMode = if (implemented.set_stageMode) &set_stageMode else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLModelElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLModelElementImpl, "init") and @hasDecl(HTMLModelElementImpl, "initOwn")) @compileError("HTMLModelElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLModelElementImpl, "init")) return HTMLModelElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLModelElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLModelElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLModelElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLModelElementImpl, "construction_args")) {
            inline for (HTMLModelElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLModelElementImpl, "deinit") and @hasDecl(HTMLModelElementImpl, "deinitOwn")) @compileError("HTMLModelElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLModelElementImpl, "deinit")) return HTMLModelElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLModelElementImpl, "deinitOwn")) HTMLModelElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLModelElement")) {
            if (comptime @hasDecl(impls.HTMLModelElement, "installHooks")) impls.HTMLModelElement.installHooks();
        }
    }

    pub fn get_ready(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_ready) @compileError("HTMLModelElementImpl declares no get_ready: HTMLModelElement.ready is not implemented");
        return try HTMLModelElementImpl.get_ready(instance);
    }

    pub fn get_boundingBoxCenter(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_boundingBoxCenter) @compileError("HTMLModelElementImpl declares no get_boundingBoxCenter: HTMLModelElement.boundingBoxCenter is not implemented");
        return try HTMLModelElementImpl.get_boundingBoxCenter(instance);
    }

    pub fn get_boundingBoxExtents(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_boundingBoxExtents) @compileError("HTMLModelElementImpl declares no get_boundingBoxExtents: HTMLModelElement.boundingBoxExtents is not implemented");
        return try HTMLModelElementImpl.get_boundingBoxExtents(instance);
    }

    pub fn get_entityTransform(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_entityTransform) @compileError("HTMLModelElementImpl declares no get_entityTransform: HTMLModelElement.entityTransform is not implemented");
        return try HTMLModelElementImpl.get_entityTransform(instance);
    }

    pub fn set_entityTransform(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_entityTransform) @compileError("HTMLModelElementImpl declares no set_entityTransform: HTMLModelElement.entityTransform is not implemented");
        try HTMLModelElementImpl.set_entityTransform(instance, value);
    }

    pub fn get_environmentMap(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_environmentMap) @compileError("HTMLModelElementImpl declares no get_environmentMap: HTMLModelElement.environmentMap is not implemented");
        return try HTMLModelElementImpl.get_environmentMap(instance);
    }

    pub fn set_environmentMap(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_environmentMap) @compileError("HTMLModelElementImpl declares no set_environmentMap: HTMLModelElement.environmentMap is not implemented");
        try HTMLModelElementImpl.set_environmentMap(instance, value);
    }

    pub fn get_environmentMapReady(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_environmentMapReady) @compileError("HTMLModelElementImpl declares no get_environmentMapReady: HTMLModelElement.environmentMapReady is not implemented");
        return try HTMLModelElementImpl.get_environmentMapReady(instance);
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [Reflect=stagemode]
    pub fn get_stageMode(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLModelElementImpl, "get_stageMode")) return try HTMLModelElementImpl.get_stageMode(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "stagemode" });
    }

    /// Extended attributes: [Reflect=stagemode]
    pub fn set_stageMode(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime @hasDecl(HTMLModelElementImpl, "set_stageMode")) return try HTMLModelElementImpl.set_stageMode(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "stagemode" }, value);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_entityTransform", 0, "DOMMatrixReadOnly" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    /// So does a promise-typed attribute's getter.
    pub const promise_returning = .{
        "get_ready",
        "get_environmentMapReady",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_ready = false, // HTMLModelElementImpl.get_ready is a NotImplemented stub
        .get_boundingBoxCenter = false, // HTMLModelElementImpl.get_boundingBoxCenter is a NotImplemented stub
        .get_boundingBoxExtents = false, // HTMLModelElementImpl.get_boundingBoxExtents is a NotImplemented stub
        .get_entityTransform = false, // HTMLModelElementImpl.get_entityTransform is a NotImplemented stub
        .set_entityTransform = false, // HTMLModelElementImpl.set_entityTransform is a NotImplemented stub
        .get_environmentMap = false, // HTMLModelElementImpl.get_environmentMap is a NotImplemented stub
        .set_environmentMap = false, // HTMLModelElementImpl.set_environmentMap is a NotImplemented stub
        .get_environmentMapReady = false, // HTMLModelElementImpl.get_environmentMapReady is a NotImplemented stub
        .get_stageMode = true,
        .set_stageMode = true,
    };
};
