//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGAElementImpl = @import("impls").SVGAElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGGraphicsElement = @import("interfaces").SVGGraphicsElement;
const SVGURIReference = @import("mixins").SVGURIReference;
const HyperlinkElementUtils = @import("mixins").HyperlinkElementUtils;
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
const SVGRect = @import("interfaces").SVGRect;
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
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const SVGMatrix = @import("interfaces").SVGMatrix;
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

pub const SVGAElement = struct {
    pub const Meta = struct {
        pub const name = "SVGAElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = SVGGraphicsElement.State;
        pub const ParentInterface = SVGGraphicsElement;
        pub const MixinTypes = &.{
            SVGURIReference,
            HyperlinkElementUtils,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGAElement", implemented, .{
            .{ "target", "get_target", null },
            .{ "download", "get_download", "set_download" },
            .{ "ping", "get_ping", "set_ping" },
            .{ "rel", "get_rel", "set_rel" },
            .{ "relList", "get_relList", "set_relList" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "href", "get_href", null },
            .{ "origin", "get_origin", null },
            .{ "protocol", "get_protocol", "set_protocol" },
            .{ "username", "get_username", "set_username" },
            .{ "password", "get_password", "set_password" },
            .{ "host", "get_host", "set_host" },
            .{ "hostname", "get_hostname", "set_hostname" },
            .{ "port", "get_port", "set_port" },
            .{ "pathname", "get_pathname", "set_pathname" },
            .{ "search", "get_search", "set_search" },
            .{ "hash", "get_hash", "set_hash" },
            .{ "hreflang", "get_hreflang", "set_hreflang" },
            .{ "type", "get_type", "set_type" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "target",
            "relList",
            "href",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_relList, .{ "relList", "value" } },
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
            "focus",
            "blur",
            "getBBox",
            "getCTM",
            "getScreenCTM",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGAElement", implemented, .{
            .{ "target", "get_target", null },
            .{ "download", "get_download", "set_download" },
            .{ "ping", "get_ping", "set_ping" },
            .{ "rel", "get_rel", "set_rel" },
            .{ "relList", "get_relList", "set_relList" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "href", "get_href", null },
            .{ "origin", "get_origin", null },
            .{ "protocol", "get_protocol", "set_protocol" },
            .{ "username", "get_username", "set_username" },
            .{ "password", "get_password", "set_password" },
            .{ "host", "get_host", "set_host" },
            .{ "hostname", "get_hostname", "set_hostname" },
            .{ "port", "get_port", "set_port" },
            .{ "pathname", "get_pathname", "set_pathname" },
            .{ "search", "get_search", "set_search" },
            .{ "hash", "get_hash", "set_hash" },
            .{ "hreflang", "get_hreflang", "set_hreflang" },
            .{ "type", "get_type", "set_type" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGAElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_target: ?*runtime.Instance = null,
            cached_relList: ?*runtime.Instance = null,
            cached_href: ?*runtime.Instance = null,
            _internal: ?*SVGAElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_download = if (implemented.get_download) &get_download else null,
        .get_hash = if (implemented.get_hash) &get_hash else null,
        .get_host = if (implemented.get_host) &get_host else null,
        .get_hostname = if (implemented.get_hostname) &get_hostname else null,
        .get_href = if (implemented.get_href) &get_href else null,
        .get_hreflang = if (implemented.get_hreflang) &get_hreflang else null,
        .get_origin = if (implemented.get_origin) &get_origin else null,
        .get_password = if (implemented.get_password) &get_password else null,
        .get_pathname = if (implemented.get_pathname) &get_pathname else null,
        .get_ping = if (implemented.get_ping) &get_ping else null,
        .get_port = if (implemented.get_port) &get_port else null,
        .get_protocol = if (implemented.get_protocol) &get_protocol else null,
        .get_referrerPolicy = if (implemented.get_referrerPolicy) &get_referrerPolicy else null,
        .get_rel = if (implemented.get_rel) &get_rel else null,
        .get_relList = if (implemented.get_relList) &get_relList else null,
        .get_search = if (implemented.get_search) &get_search else null,
        .get_target = if (implemented.get_target) &get_target else null,
        .get_type = if (implemented.get_type) &get_type else null,
        .get_username = if (implemented.get_username) &get_username else null,

        .set_download = if (implemented.set_download) &set_download else null,
        .set_hash = if (implemented.set_hash) &set_hash else null,
        .set_host = if (implemented.set_host) &set_host else null,
        .set_hostname = if (implemented.set_hostname) &set_hostname else null,
        .set_hreflang = if (implemented.set_hreflang) &set_hreflang else null,
        .set_password = if (implemented.set_password) &set_password else null,
        .set_pathname = if (implemented.set_pathname) &set_pathname else null,
        .set_ping = if (implemented.set_ping) &set_ping else null,
        .set_port = if (implemented.set_port) &set_port else null,
        .set_protocol = if (implemented.set_protocol) &set_protocol else null,
        .set_referrerPolicy = if (implemented.set_referrerPolicy) &set_referrerPolicy else null,
        .set_rel = if (implemented.set_rel) &set_rel else null,
        .set_relList = if (implemented.set_relList) &set_relList else null,
        .set_search = if (implemented.set_search) &set_search else null,
        .set_type = if (implemented.set_type) &set_type else null,
        .set_username = if (implemented.set_username) &set_username else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGAElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGAElementImpl, "init") and @hasDecl(SVGAElementImpl, "initOwn")) @compileError("SVGAElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGAElementImpl, "init")) return SVGAElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGAElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGAElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGAElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGAElementImpl, "construction_args")) {
            inline for (SVGAElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGAElementImpl, "deinit") and @hasDecl(SVGAElementImpl, "deinitOwn")) @compileError("SVGAElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGAElementImpl, "deinit")) return SVGAElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGAElementImpl, "deinitOwn")) SVGAElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGAElement")) {
            if (comptime @hasDecl(impls.SVGAElement, "installHooks")) impls.SVGAElement.installHooks();
        }
    }

    /// Extended attributes: [Reflect], [SameObject]
    pub fn get_target(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_target) @compileError("SVGAElementImpl declares no get_target: SVGAElement.target is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_target) |cached| {
            return cached;
        }
        const value = try SVGAElementImpl.get_target(instance);
        try @import("dom").same_object_cache.made(instance, value, "target", .per_miss);
        state.own.cached_target = value;
        return value;
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [Reflect]
    pub fn get_download(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !@hasDecl(SVGAElementImpl, "get_download")) @compileError("SVGAElementImpl.get_download was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return try reflection.get(runtime.DOMString, instance, .{ .name = "download" });
    }

    /// Extended attributes: [Reflect]
    pub fn set_download(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !@hasDecl(SVGAElementImpl, "set_download")) @compileError("SVGAElementImpl.set_download was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try reflection.set(runtime.DOMString, instance, .{ .name = "download" }, value);
    }

    /// Extended attributes: [Reflect]
    pub fn get_ping(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !@hasDecl(SVGAElementImpl, "get_ping")) @compileError("SVGAElementImpl.get_ping was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return try reflection.get(runtime.USVString, instance, .{ .name = "ping" });
    }

    /// Extended attributes: [Reflect]
    pub fn set_ping(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !@hasDecl(SVGAElementImpl, "set_ping")) @compileError("SVGAElementImpl.set_ping was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try reflection.set(runtime.USVString, instance, .{ .name = "ping" }, value);
    }

    /// Extended attributes: [Reflect]
    pub fn get_rel(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(SVGAElementImpl, "get_rel")) return try SVGAElementImpl.get_rel(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "rel" });
    }

    /// Extended attributes: [Reflect]
    pub fn set_rel(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime @hasDecl(SVGAElementImpl, "set_rel")) return try SVGAElementImpl.set_rel(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "rel" }, value);
    }

    /// Extended attributes: [Reflect="rel"], [SameObject], [PutForwards=value]
    pub fn get_relList(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_relList) |cached| {
            return cached;
        }
        const value = if (comptime @hasDecl(SVGAElementImpl, "get_relList")) try SVGAElementImpl.get_relList(instance) else try reflection.get(*runtime.Instance, instance, .{ .name = "rel" });
        try @import("dom").same_object_cache.made(instance, value, "relList", @as(@import("dom").same_object_cache.Made, if (comptime @hasDecl(SVGAElementImpl, "get_relList")) .impl_keeps else .per_miss));
        state.own.cached_relList = value;
        return value;
    }

    /// Extended attributes: [Reflect="rel"], [SameObject], [PutForwards=value]
    pub fn set_relList(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'relList' forwards to 'value' on the attribute's value
        const target = try get_relList(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "value", value);
    }

    pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_referrerPolicy) @compileError("SVGAElementImpl declares no get_referrerPolicy: SVGAElement.referrerPolicy is not implemented");
        return try SVGAElementImpl.get_referrerPolicy(instance);
    }

    pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_referrerPolicy) @compileError("SVGAElementImpl declares no set_referrerPolicy: SVGAElement.referrerPolicy is not implemented");
        try SVGAElementImpl.set_referrerPolicy(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_href(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_href) |cached| {
            return cached;
        }
        const value = try mixins.SVGURIReference.get_href(instance);
        try @import("dom").same_object_cache.made(instance, value, "href", .per_miss);
        state.own.cached_href = value;
        return value;
    }

    pub const get_origin = mixins.HyperlinkElementUtils.get_origin;

    /// Extended attributes: [CEReactions]
    pub const get_protocol = mixins.HyperlinkElementUtils.get_protocol;
    pub const set_protocol = mixins.HyperlinkElementUtils.set_protocol;

    /// Extended attributes: [CEReactions]
    pub const get_username = mixins.HyperlinkElementUtils.get_username;
    pub const set_username = mixins.HyperlinkElementUtils.set_username;

    /// Extended attributes: [CEReactions]
    pub const get_password = mixins.HyperlinkElementUtils.get_password;
    pub const set_password = mixins.HyperlinkElementUtils.set_password;

    /// Extended attributes: [CEReactions]
    pub const get_host = mixins.HyperlinkElementUtils.get_host;
    pub const set_host = mixins.HyperlinkElementUtils.set_host;

    /// Extended attributes: [CEReactions]
    pub const get_hostname = mixins.HyperlinkElementUtils.get_hostname;
    pub const set_hostname = mixins.HyperlinkElementUtils.set_hostname;

    /// Extended attributes: [CEReactions]
    pub const get_port = mixins.HyperlinkElementUtils.get_port;
    pub const set_port = mixins.HyperlinkElementUtils.set_port;

    /// Extended attributes: [CEReactions]
    pub const get_pathname = mixins.HyperlinkElementUtils.get_pathname;
    pub const set_pathname = mixins.HyperlinkElementUtils.set_pathname;

    /// Extended attributes: [CEReactions]
    pub const get_search = mixins.HyperlinkElementUtils.get_search;
    pub const set_search = mixins.HyperlinkElementUtils.set_search;

    /// Extended attributes: [CEReactions]
    pub const get_hash = mixins.HyperlinkElementUtils.get_hash;
    pub const set_hash = mixins.HyperlinkElementUtils.set_hash;

    /// Extended attributes: [CEReactions], [Reflect]
    pub const get_hreflang = mixins.HyperlinkElementUtils.get_hreflang;
    pub const set_hreflang = mixins.HyperlinkElementUtils.set_hreflang;

    /// Extended attributes: [CEReactions], [Reflect]
    pub const get_type = mixins.HyperlinkElementUtils.get_type;
    pub const set_type = mixins.HyperlinkElementUtils.set_type;

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_protocol",
        "set_username",
        "set_password",
        "set_host",
        "set_hostname",
        "set_port",
        "set_pathname",
        "set_search",
        "set_hash",
        "set_hreflang",
        "set_type",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_target = @hasDecl(SVGAElementImpl, "get_target"),
        .get_download = true,
        .set_download = true,
        .get_ping = true,
        .set_ping = true,
        .get_rel = true,
        .set_rel = true,
        .get_relList = true,
        .set_relList = true,
        .get_referrerPolicy = @hasDecl(SVGAElementImpl, "get_referrerPolicy"),
        .set_referrerPolicy = @hasDecl(SVGAElementImpl, "set_referrerPolicy"),
        .get_href = mixins.SVGURIReference.implemented.get_href,
        .get_origin = mixins.HyperlinkElementUtils.implemented.get_origin,
        .get_protocol = mixins.HyperlinkElementUtils.implemented.get_protocol,
        .set_protocol = mixins.HyperlinkElementUtils.implemented.set_protocol,
        .get_username = mixins.HyperlinkElementUtils.implemented.get_username,
        .set_username = mixins.HyperlinkElementUtils.implemented.set_username,
        .get_password = mixins.HyperlinkElementUtils.implemented.get_password,
        .set_password = mixins.HyperlinkElementUtils.implemented.set_password,
        .get_host = mixins.HyperlinkElementUtils.implemented.get_host,
        .set_host = mixins.HyperlinkElementUtils.implemented.set_host,
        .get_hostname = mixins.HyperlinkElementUtils.implemented.get_hostname,
        .set_hostname = mixins.HyperlinkElementUtils.implemented.set_hostname,
        .get_port = mixins.HyperlinkElementUtils.implemented.get_port,
        .set_port = mixins.HyperlinkElementUtils.implemented.set_port,
        .get_pathname = mixins.HyperlinkElementUtils.implemented.get_pathname,
        .set_pathname = mixins.HyperlinkElementUtils.implemented.set_pathname,
        .get_search = mixins.HyperlinkElementUtils.implemented.get_search,
        .set_search = mixins.HyperlinkElementUtils.implemented.set_search,
        .get_hash = mixins.HyperlinkElementUtils.implemented.get_hash,
        .set_hash = mixins.HyperlinkElementUtils.implemented.set_hash,
        .get_hreflang = mixins.HyperlinkElementUtils.implemented.get_hreflang,
        .set_hreflang = mixins.HyperlinkElementUtils.implemented.set_hreflang,
        .get_type = mixins.HyperlinkElementUtils.implemented.get_type,
        .set_type = mixins.HyperlinkElementUtils.implemented.set_type,
    };
};
