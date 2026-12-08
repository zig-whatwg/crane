//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLBodyElementImpl = @import("impls").HTMLBodyElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
const WindowEventHandlers = @import("mixins").WindowEventHandlers;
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
const DOMRect = @import("interfaces").DOMRect;
const ElementInternals = @import("interfaces").ElementInternals;
const ViewTransition = @import("interfaces").ViewTransition;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const EventHandler = @import("typedefs").EventHandler;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const OnBeforeUnloadEventHandler = @import("typedefs").OnBeforeUnloadEventHandler;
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

pub const HTMLBodyElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLBodyElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{
            WindowEventHandlers,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLBodyElement", implemented, .{
            .{ "onorientationchange", "get_onorientationchange", "set_onorientationchange" },
            .{ "text", "get_text", "set_text" },
            .{ "link", "get_link", "set_link" },
            .{ "vLink", "get_vLink", "set_vLink" },
            .{ "aLink", "get_aLink", "set_aLink" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
            .{ "background", "get_background", "set_background" },
            .{ "onafterprint", "get_onafterprint", "set_onafterprint" },
            .{ "onbeforeprint", "get_onbeforeprint", "set_onbeforeprint" },
            .{ "onbeforeunload", "get_onbeforeunload", "set_onbeforeunload" },
            .{ "onhashchange", "get_onhashchange", "set_onhashchange" },
            .{ "onlanguagechange", "get_onlanguagechange", "set_onlanguagechange" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
            .{ "onoffline", "get_onoffline", "set_onoffline" },
            .{ "ononline", "get_ononline", "set_ononline" },
            .{ "onpagehide", "get_onpagehide", "set_onpagehide" },
            .{ "onpagereveal", "get_onpagereveal", "set_onpagereveal" },
            .{ "onpageshow", "get_onpageshow", "set_onpageshow" },
            .{ "onpageswap", "get_onpageswap", "set_onpageswap" },
            .{ "onpopstate", "get_onpopstate", "set_onpopstate" },
            .{ "onrejectionhandled", "get_onrejectionhandled", "set_onrejectionhandled" },
            .{ "onstorage", "get_onstorage", "set_onstorage" },
            .{ "onunhandledrejection", "get_onunhandledrejection", "set_onunhandledrejection" },
            .{ "onunload", "get_onunload", "set_onunload" },
            .{ "ongamepadconnected", "get_ongamepadconnected", "set_ongamepadconnected" },
            .{ "ongamepaddisconnected", "get_ongamepaddisconnected", "set_ongamepaddisconnected" },
            .{ "onportalactivate", "get_onportalactivate", "set_onportalactivate" },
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
        pub const eager_properties = webidl.exposure.attributes("HTMLBodyElement", implemented, .{
            .{ "onorientationchange", "get_onorientationchange", "set_onorientationchange" },
            .{ "text", "get_text", "set_text" },
            .{ "link", "get_link", "set_link" },
            .{ "vLink", "get_vLink", "set_vLink" },
            .{ "aLink", "get_aLink", "set_aLink" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
            .{ "background", "get_background", "set_background" },
            .{ "onafterprint", "get_onafterprint", "set_onafterprint" },
            .{ "onbeforeprint", "get_onbeforeprint", "set_onbeforeprint" },
            .{ "onbeforeunload", "get_onbeforeunload", "set_onbeforeunload" },
            .{ "onhashchange", "get_onhashchange", "set_onhashchange" },
            .{ "onlanguagechange", "get_onlanguagechange", "set_onlanguagechange" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
            .{ "onoffline", "get_onoffline", "set_onoffline" },
            .{ "ononline", "get_ononline", "set_ononline" },
            .{ "onpagehide", "get_onpagehide", "set_onpagehide" },
            .{ "onpagereveal", "get_onpagereveal", "set_onpagereveal" },
            .{ "onpageshow", "get_onpageshow", "set_onpageshow" },
            .{ "onpageswap", "get_onpageswap", "set_onpageswap" },
            .{ "onpopstate", "get_onpopstate", "set_onpopstate" },
            .{ "onrejectionhandled", "get_onrejectionhandled", "set_onrejectionhandled" },
            .{ "onstorage", "get_onstorage", "set_onstorage" },
            .{ "onunhandledrejection", "get_onunhandledrejection", "set_onunhandledrejection" },
            .{ "onunload", "get_onunload", "set_onunload" },
            .{ "ongamepadconnected", "get_ongamepadconnected", "set_ongamepadconnected" },
            .{ "ongamepaddisconnected", "get_ongamepaddisconnected", "set_ongamepaddisconnected" },
            .{ "onportalactivate", "get_onportalactivate", "set_onportalactivate" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLBodyElement", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    /// HTML 3.2.3 [HTMLConstructor]: the constructor's steps are HTML's "HTML
    /// element constructors" - the binding runs them with
    /// engine.HostHooks.htmlConstructor.
    pub const html_constructor = true;

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HTMLBodyElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_aLink = if (implemented.get_aLink) &get_aLink else null,
        .get_background = if (implemented.get_background) &get_background else null,
        .get_bgColor = if (implemented.get_bgColor) &get_bgColor else null,
        .get_link = if (implemented.get_link) &get_link else null,
        .get_onafterprint = if (implemented.get_onafterprint) &get_onafterprint else null,
        .get_onbeforeprint = if (implemented.get_onbeforeprint) &get_onbeforeprint else null,
        .get_onbeforeunload = if (implemented.get_onbeforeunload) &get_onbeforeunload else null,
        .get_ongamepadconnected = if (implemented.get_ongamepadconnected) &get_ongamepadconnected else null,
        .get_ongamepaddisconnected = if (implemented.get_ongamepaddisconnected) &get_ongamepaddisconnected else null,
        .get_onhashchange = if (implemented.get_onhashchange) &get_onhashchange else null,
        .get_onlanguagechange = if (implemented.get_onlanguagechange) &get_onlanguagechange else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onmessageerror = if (implemented.get_onmessageerror) &get_onmessageerror else null,
        .get_onoffline = if (implemented.get_onoffline) &get_onoffline else null,
        .get_ononline = if (implemented.get_ononline) &get_ononline else null,
        .get_onorientationchange = if (implemented.get_onorientationchange) &get_onorientationchange else null,
        .get_onpagehide = if (implemented.get_onpagehide) &get_onpagehide else null,
        .get_onpagereveal = if (implemented.get_onpagereveal) &get_onpagereveal else null,
        .get_onpageshow = if (implemented.get_onpageshow) &get_onpageshow else null,
        .get_onpageswap = if (implemented.get_onpageswap) &get_onpageswap else null,
        .get_onpopstate = if (implemented.get_onpopstate) &get_onpopstate else null,
        .get_onportalactivate = if (implemented.get_onportalactivate) &get_onportalactivate else null,
        .get_onrejectionhandled = if (implemented.get_onrejectionhandled) &get_onrejectionhandled else null,
        .get_onstorage = if (implemented.get_onstorage) &get_onstorage else null,
        .get_onunhandledrejection = if (implemented.get_onunhandledrejection) &get_onunhandledrejection else null,
        .get_onunload = if (implemented.get_onunload) &get_onunload else null,
        .get_text = if (implemented.get_text) &get_text else null,
        .get_vLink = if (implemented.get_vLink) &get_vLink else null,

        .set_aLink = if (implemented.set_aLink) &set_aLink else null,
        .set_background = if (implemented.set_background) &set_background else null,
        .set_bgColor = if (implemented.set_bgColor) &set_bgColor else null,
        .set_link = if (implemented.set_link) &set_link else null,
        .set_onafterprint = if (implemented.set_onafterprint) &set_onafterprint else null,
        .set_onbeforeprint = if (implemented.set_onbeforeprint) &set_onbeforeprint else null,
        .set_onbeforeunload = if (implemented.set_onbeforeunload) &set_onbeforeunload else null,
        .set_ongamepadconnected = if (implemented.set_ongamepadconnected) &set_ongamepadconnected else null,
        .set_ongamepaddisconnected = if (implemented.set_ongamepaddisconnected) &set_ongamepaddisconnected else null,
        .set_onhashchange = if (implemented.set_onhashchange) &set_onhashchange else null,
        .set_onlanguagechange = if (implemented.set_onlanguagechange) &set_onlanguagechange else null,
        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,
        .set_onmessageerror = if (implemented.set_onmessageerror) &set_onmessageerror else null,
        .set_onoffline = if (implemented.set_onoffline) &set_onoffline else null,
        .set_ononline = if (implemented.set_ononline) &set_ononline else null,
        .set_onorientationchange = if (implemented.set_onorientationchange) &set_onorientationchange else null,
        .set_onpagehide = if (implemented.set_onpagehide) &set_onpagehide else null,
        .set_onpagereveal = if (implemented.set_onpagereveal) &set_onpagereveal else null,
        .set_onpageshow = if (implemented.set_onpageshow) &set_onpageshow else null,
        .set_onpageswap = if (implemented.set_onpageswap) &set_onpageswap else null,
        .set_onpopstate = if (implemented.set_onpopstate) &set_onpopstate else null,
        .set_onportalactivate = if (implemented.set_onportalactivate) &set_onportalactivate else null,
        .set_onrejectionhandled = if (implemented.set_onrejectionhandled) &set_onrejectionhandled else null,
        .set_onstorage = if (implemented.set_onstorage) &set_onstorage else null,
        .set_onunhandledrejection = if (implemented.set_onunhandledrejection) &set_onunhandledrejection else null,
        .set_onunload = if (implemented.set_onunload) &set_onunload else null,
        .set_text = if (implemented.set_text) &set_text else null,
        .set_vLink = if (implemented.set_vLink) &set_vLink else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLBodyElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLBodyElementImpl, "init") and @hasDecl(HTMLBodyElementImpl, "initOwn")) @compileError("HTMLBodyElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLBodyElementImpl, "init")) return HTMLBodyElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLBodyElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLBodyElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLBodyElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLBodyElementImpl, "construction_args")) {
            inline for (HTMLBodyElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLBodyElementImpl, "deinit") and @hasDecl(HTMLBodyElementImpl, "deinitOwn")) @compileError("HTMLBodyElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLBodyElementImpl, "deinit")) return HTMLBodyElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLBodyElementImpl, "deinitOwn")) HTMLBodyElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLBodyElement")) {
            if (comptime @hasDecl(impls.HTMLBodyElement, "installHooks")) impls.HTMLBodyElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLBodyElementImpl declares no call_constructor: HTMLBodyElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLBodyElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLBodyElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLBodyElementImpl.call_constructor(ctx);
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onorientationchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(HTMLBodyElementImpl, "get_onorientationchange")) return try HTMLBodyElementImpl.get_onorientationchange(instance);
        return event_handlers.value(EventHandler, instance, "onorientationchange");
    }

    pub fn set_onorientationchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(HTMLBodyElementImpl, "set_onorientationchange")) return try HTMLBodyElementImpl.set_onorientationchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onorientationchange", value);
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_text(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLBodyElementImpl, "get_text")) return try HTMLBodyElementImpl.get_text(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "text" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_text(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLBodyElementImpl, "set_text")) return try HTMLBodyElementImpl.set_text(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "text" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_link(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLBodyElementImpl, "get_link")) return try HTMLBodyElementImpl.get_link(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "link" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_link(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLBodyElementImpl, "set_link")) return try HTMLBodyElementImpl.set_link(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "link" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_vLink(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLBodyElementImpl, "get_vLink")) return try HTMLBodyElementImpl.get_vLink(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "vlink" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_vLink(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLBodyElementImpl, "set_vLink")) return try HTMLBodyElementImpl.set_vLink(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "vlink" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_aLink(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLBodyElementImpl, "get_aLink")) return try HTMLBodyElementImpl.get_aLink(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "alink" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_aLink(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLBodyElementImpl, "set_aLink")) return try HTMLBodyElementImpl.set_aLink(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "alink" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_bgColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLBodyElementImpl, "get_bgColor")) return try HTMLBodyElementImpl.get_bgColor(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "bgcolor" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_bgColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLBodyElementImpl, "set_bgColor")) return try HTMLBodyElementImpl.set_bgColor(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "bgcolor" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_background(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLBodyElementImpl, "get_background")) return try HTMLBodyElementImpl.get_background(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "background" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_background(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLBodyElementImpl, "set_background")) return try HTMLBodyElementImpl.set_background(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "background" }, value);
    }

    pub const get_onafterprint = mixins.WindowEventHandlers.get_onafterprint;
    pub const set_onafterprint = mixins.WindowEventHandlers.set_onafterprint;

    pub const get_onbeforeprint = mixins.WindowEventHandlers.get_onbeforeprint;
    pub const set_onbeforeprint = mixins.WindowEventHandlers.set_onbeforeprint;

    pub const get_onbeforeunload = mixins.WindowEventHandlers.get_onbeforeunload;
    pub const set_onbeforeunload = mixins.WindowEventHandlers.set_onbeforeunload;

    pub const get_onhashchange = mixins.WindowEventHandlers.get_onhashchange;
    pub const set_onhashchange = mixins.WindowEventHandlers.set_onhashchange;

    pub const get_onlanguagechange = mixins.WindowEventHandlers.get_onlanguagechange;
    pub const set_onlanguagechange = mixins.WindowEventHandlers.set_onlanguagechange;

    pub const get_onmessage = mixins.WindowEventHandlers.get_onmessage;
    pub const set_onmessage = mixins.WindowEventHandlers.set_onmessage;

    pub const get_onmessageerror = mixins.WindowEventHandlers.get_onmessageerror;
    pub const set_onmessageerror = mixins.WindowEventHandlers.set_onmessageerror;

    pub const get_onoffline = mixins.WindowEventHandlers.get_onoffline;
    pub const set_onoffline = mixins.WindowEventHandlers.set_onoffline;

    pub const get_ononline = mixins.WindowEventHandlers.get_ononline;
    pub const set_ononline = mixins.WindowEventHandlers.set_ononline;

    pub const get_onpagehide = mixins.WindowEventHandlers.get_onpagehide;
    pub const set_onpagehide = mixins.WindowEventHandlers.set_onpagehide;

    pub const get_onpagereveal = mixins.WindowEventHandlers.get_onpagereveal;
    pub const set_onpagereveal = mixins.WindowEventHandlers.set_onpagereveal;

    pub const get_onpageshow = mixins.WindowEventHandlers.get_onpageshow;
    pub const set_onpageshow = mixins.WindowEventHandlers.set_onpageshow;

    pub const get_onpageswap = mixins.WindowEventHandlers.get_onpageswap;
    pub const set_onpageswap = mixins.WindowEventHandlers.set_onpageswap;

    pub const get_onpopstate = mixins.WindowEventHandlers.get_onpopstate;
    pub const set_onpopstate = mixins.WindowEventHandlers.set_onpopstate;

    pub const get_onrejectionhandled = mixins.WindowEventHandlers.get_onrejectionhandled;
    pub const set_onrejectionhandled = mixins.WindowEventHandlers.set_onrejectionhandled;

    pub const get_onstorage = mixins.WindowEventHandlers.get_onstorage;
    pub const set_onstorage = mixins.WindowEventHandlers.set_onstorage;

    pub const get_onunhandledrejection = mixins.WindowEventHandlers.get_onunhandledrejection;
    pub const set_onunhandledrejection = mixins.WindowEventHandlers.set_onunhandledrejection;

    pub const get_onunload = mixins.WindowEventHandlers.get_onunload;
    pub const set_onunload = mixins.WindowEventHandlers.set_onunload;

    pub const get_ongamepadconnected = mixins.WindowEventHandlers.get_ongamepadconnected;
    pub const set_ongamepadconnected = mixins.WindowEventHandlers.set_ongamepadconnected;

    pub const get_ongamepaddisconnected = mixins.WindowEventHandlers.get_ongamepaddisconnected;
    pub const set_ongamepaddisconnected = mixins.WindowEventHandlers.set_ongamepaddisconnected;

    pub const get_onportalactivate = mixins.WindowEventHandlers.get_onportalactivate;
    pub const set_onportalactivate = mixins.WindowEventHandlers.set_onportalactivate;

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_text", 0b1 },
        .{ "set_link", 0b1 },
        .{ "set_vLink", 0b1 },
        .{ "set_aLink", 0b1 },
        .{ "set_bgColor", 0b1 },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onorientationchange", "set_onafterprint", "set_onbeforeprint", "set_onbeforeunload", "set_onhashchange", "set_onlanguagechange", "set_onmessage", "set_onmessageerror", "set_onoffline", "set_ononline", "set_onpagehide", "set_onpagereveal", "set_onpageshow", "set_onpageswap", "set_onpopstate", "set_onrejectionhandled", "set_onstorage", "set_onunhandledrejection", "set_onunload", "set_ongamepadconnected", "set_ongamepaddisconnected", "set_onportalactivate" };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_text",
        "set_link",
        "set_vLink",
        "set_aLink",
        "set_bgColor",
        "set_background",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_onorientationchange = true,
        .set_onorientationchange = true,
        .get_text = true,
        .set_text = true,
        .get_link = true,
        .set_link = true,
        .get_vLink = true,
        .set_vLink = true,
        .get_aLink = true,
        .set_aLink = true,
        .get_bgColor = true,
        .set_bgColor = true,
        .get_background = true,
        .set_background = true,
        .get_onafterprint = mixins.WindowEventHandlers.implemented.get_onafterprint,
        .set_onafterprint = mixins.WindowEventHandlers.implemented.set_onafterprint,
        .get_onbeforeprint = mixins.WindowEventHandlers.implemented.get_onbeforeprint,
        .set_onbeforeprint = mixins.WindowEventHandlers.implemented.set_onbeforeprint,
        .get_onbeforeunload = mixins.WindowEventHandlers.implemented.get_onbeforeunload,
        .set_onbeforeunload = mixins.WindowEventHandlers.implemented.set_onbeforeunload,
        .get_onhashchange = mixins.WindowEventHandlers.implemented.get_onhashchange,
        .set_onhashchange = mixins.WindowEventHandlers.implemented.set_onhashchange,
        .get_onlanguagechange = mixins.WindowEventHandlers.implemented.get_onlanguagechange,
        .set_onlanguagechange = mixins.WindowEventHandlers.implemented.set_onlanguagechange,
        .get_onmessage = mixins.WindowEventHandlers.implemented.get_onmessage,
        .set_onmessage = mixins.WindowEventHandlers.implemented.set_onmessage,
        .get_onmessageerror = mixins.WindowEventHandlers.implemented.get_onmessageerror,
        .set_onmessageerror = mixins.WindowEventHandlers.implemented.set_onmessageerror,
        .get_onoffline = mixins.WindowEventHandlers.implemented.get_onoffline,
        .set_onoffline = mixins.WindowEventHandlers.implemented.set_onoffline,
        .get_ononline = mixins.WindowEventHandlers.implemented.get_ononline,
        .set_ononline = mixins.WindowEventHandlers.implemented.set_ononline,
        .get_onpagehide = mixins.WindowEventHandlers.implemented.get_onpagehide,
        .set_onpagehide = mixins.WindowEventHandlers.implemented.set_onpagehide,
        .get_onpagereveal = mixins.WindowEventHandlers.implemented.get_onpagereveal,
        .set_onpagereveal = mixins.WindowEventHandlers.implemented.set_onpagereveal,
        .get_onpageshow = mixins.WindowEventHandlers.implemented.get_onpageshow,
        .set_onpageshow = mixins.WindowEventHandlers.implemented.set_onpageshow,
        .get_onpageswap = mixins.WindowEventHandlers.implemented.get_onpageswap,
        .set_onpageswap = mixins.WindowEventHandlers.implemented.set_onpageswap,
        .get_onpopstate = mixins.WindowEventHandlers.implemented.get_onpopstate,
        .set_onpopstate = mixins.WindowEventHandlers.implemented.set_onpopstate,
        .get_onrejectionhandled = mixins.WindowEventHandlers.implemented.get_onrejectionhandled,
        .set_onrejectionhandled = mixins.WindowEventHandlers.implemented.set_onrejectionhandled,
        .get_onstorage = mixins.WindowEventHandlers.implemented.get_onstorage,
        .set_onstorage = mixins.WindowEventHandlers.implemented.set_onstorage,
        .get_onunhandledrejection = mixins.WindowEventHandlers.implemented.get_onunhandledrejection,
        .set_onunhandledrejection = mixins.WindowEventHandlers.implemented.set_onunhandledrejection,
        .get_onunload = mixins.WindowEventHandlers.implemented.get_onunload,
        .set_onunload = mixins.WindowEventHandlers.implemented.set_onunload,
        .get_ongamepadconnected = mixins.WindowEventHandlers.implemented.get_ongamepadconnected,
        .set_ongamepadconnected = mixins.WindowEventHandlers.implemented.set_ongamepadconnected,
        .get_ongamepaddisconnected = mixins.WindowEventHandlers.implemented.get_ongamepaddisconnected,
        .set_ongamepaddisconnected = mixins.WindowEventHandlers.implemented.set_ongamepaddisconnected,
        .get_onportalactivate = mixins.WindowEventHandlers.implemented.get_onportalactivate,
        .set_onportalactivate = mixins.WindowEventHandlers.implemented.set_onportalactivate,
        .call_constructor = @hasDecl(HTMLBodyElementImpl, "call_constructor"),
    };
};
