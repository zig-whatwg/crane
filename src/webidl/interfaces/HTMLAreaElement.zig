//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLAreaElementImpl = @import("impls").HTMLAreaElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
const HyperlinkElementUtils = @import("mixins").HyperlinkElementUtils;
const HTMLHyperlinkElementUtils = @import("mixins").HTMLHyperlinkElementUtils;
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

pub const HTMLAreaElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLAreaElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{
            HyperlinkElementUtils,
            HTMLHyperlinkElementUtils,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLAreaElement", implemented, .{
            .{ "alt", "get_alt", "set_alt" },
            .{ "coords", "get_coords", "set_coords" },
            .{ "shape", "get_shape", "set_shape" },
            .{ "download", "get_download", "set_download" },
            .{ "ping", "get_ping", "set_ping" },
            .{ "rel", "get_rel", "set_rel" },
            .{ "relList", "get_relList", "set_relList" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "noHref", "get_noHref", "set_noHref" },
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
            .{ "href", "get_href", "set_href" },
            .{ "target", "get_target", "set_target" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "relList",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_relList, .{ "relList", "value" } },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toString", "get_href", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toString",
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
            "click",
            "attachInternals",
            "showPopover",
            "hidePopover",
            "togglePopover",
            "focus",
            "blur",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HTMLAreaElement", implemented, .{
            .{ "alt", "get_alt", "set_alt" },
            .{ "coords", "get_coords", "set_coords" },
            .{ "shape", "get_shape", "set_shape" },
            .{ "download", "get_download", "set_download" },
            .{ "ping", "get_ping", "set_ping" },
            .{ "rel", "get_rel", "set_rel" },
            .{ "relList", "get_relList", "set_relList" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "noHref", "get_noHref", "set_noHref" },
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
            .{ "href", "get_href", "set_href" },
            .{ "target", "get_target", "set_target" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLAreaElement", implemented, .{});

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
            cached_relList: ?*runtime.Instance = null,
            _internal: ?*HTMLAreaElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_alt = if (implemented.get_alt) &get_alt else null,
        .get_coords = if (implemented.get_coords) &get_coords else null,
        .get_download = if (implemented.get_download) &get_download else null,
        .get_hash = if (implemented.get_hash) &get_hash else null,
        .get_host = if (implemented.get_host) &get_host else null,
        .get_hostname = if (implemented.get_hostname) &get_hostname else null,
        .get_href = if (implemented.get_href) &get_href else null,
        .get_hreflang = if (implemented.get_hreflang) &get_hreflang else null,
        .get_noHref = if (implemented.get_noHref) &get_noHref else null,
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
        .get_shape = if (implemented.get_shape) &get_shape else null,
        .get_target = if (implemented.get_target) &get_target else null,
        .get_type = if (implemented.get_type) &get_type else null,
        .get_username = if (implemented.get_username) &get_username else null,

        .set_alt = if (implemented.set_alt) &set_alt else null,
        .set_coords = if (implemented.set_coords) &set_coords else null,
        .set_download = if (implemented.set_download) &set_download else null,
        .set_hash = if (implemented.set_hash) &set_hash else null,
        .set_host = if (implemented.set_host) &set_host else null,
        .set_hostname = if (implemented.set_hostname) &set_hostname else null,
        .set_href = if (implemented.set_href) &set_href else null,
        .set_hreflang = if (implemented.set_hreflang) &set_hreflang else null,
        .set_noHref = if (implemented.set_noHref) &set_noHref else null,
        .set_password = if (implemented.set_password) &set_password else null,
        .set_pathname = if (implemented.set_pathname) &set_pathname else null,
        .set_ping = if (implemented.set_ping) &set_ping else null,
        .set_port = if (implemented.set_port) &set_port else null,
        .set_protocol = if (implemented.set_protocol) &set_protocol else null,
        .set_referrerPolicy = if (implemented.set_referrerPolicy) &set_referrerPolicy else null,
        .set_rel = if (implemented.set_rel) &set_rel else null,
        .set_relList = if (implemented.set_relList) &set_relList else null,
        .set_search = if (implemented.set_search) &set_search else null,
        .set_shape = if (implemented.set_shape) &set_shape else null,
        .set_target = if (implemented.set_target) &set_target else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLAreaElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLAreaElementImpl, "init") and @hasDecl(HTMLAreaElementImpl, "initOwn")) @compileError("HTMLAreaElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLAreaElementImpl, "init")) return HTMLAreaElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLAreaElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLAreaElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLAreaElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLAreaElementImpl, "construction_args")) {
            inline for (HTMLAreaElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLAreaElementImpl, "deinit") and @hasDecl(HTMLAreaElementImpl, "deinitOwn")) @compileError("HTMLAreaElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(HTMLAreaElementImpl, "deinit")) return HTMLAreaElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLAreaElementImpl, "deinitOwn")) HTMLAreaElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLAreaElement")) {
            if (comptime @hasDecl(impls.HTMLAreaElement, "installHooks")) impls.HTMLAreaElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLAreaElementImpl declares no call_constructor: HTMLAreaElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLAreaElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLAreaElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLAreaElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_alt(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLAreaElementImpl, "get_alt")) return try HTMLAreaElementImpl.get_alt(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "alt" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_alt(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLAreaElementImpl, "set_alt")) return try HTMLAreaElementImpl.set_alt(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "alt" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_coords(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLAreaElementImpl, "get_coords")) return try HTMLAreaElementImpl.get_coords(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "coords" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_coords(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLAreaElementImpl, "set_coords")) return try HTMLAreaElementImpl.set_coords(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "coords" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_shape(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLAreaElementImpl, "get_shape")) return try HTMLAreaElementImpl.get_shape(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "shape" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_shape(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLAreaElementImpl, "set_shape")) return try HTMLAreaElementImpl.set_shape(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "shape" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_download(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLAreaElementImpl, "get_download")) return try HTMLAreaElementImpl.get_download(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "download" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_download(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLAreaElementImpl, "set_download")) return try HTMLAreaElementImpl.set_download(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "download" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_ping(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLAreaElementImpl, "get_ping")) return try HTMLAreaElementImpl.get_ping(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "ping" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_ping(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLAreaElementImpl, "set_ping")) return try HTMLAreaElementImpl.set_ping(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "ping" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_rel(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLAreaElementImpl, "get_rel")) return try HTMLAreaElementImpl.get_rel(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "rel" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_rel(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLAreaElementImpl, "set_rel")) return try HTMLAreaElementImpl.set_rel(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "rel" }, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect="rel"]
    pub fn get_relList(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_relList) |cached| {
            return cached;
        }
        const value = if (comptime @hasDecl(HTMLAreaElementImpl, "get_relList")) try HTMLAreaElementImpl.get_relList(instance) else try reflection.get(*runtime.Instance, instance, .{ .name = "rel" });
        try @import("dom").same_object_cache.made(instance, value, "relList", .per_miss);
        state.own.cached_relList = value;
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect="rel"]
    pub fn set_relList(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'relList' forwards to 'value' on the attribute's value
        const target = try get_relList(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "value", value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_referrerPolicy) @compileError("HTMLAreaElementImpl declares no get_referrerPolicy: HTMLAreaElement.referrerPolicy is not implemented");
        return try HTMLAreaElementImpl.get_referrerPolicy(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_referrerPolicy) @compileError("HTMLAreaElementImpl declares no set_referrerPolicy: HTMLAreaElement.referrerPolicy is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLAreaElementImpl.set_referrerPolicy(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_noHref(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLAreaElementImpl, "get_noHref")) return try HTMLAreaElementImpl.get_noHref(instance);
        return try reflection.get(bool, instance, .{ .name = "nohref" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_noHref(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLAreaElementImpl, "set_noHref")) return try HTMLAreaElementImpl.set_noHref(instance, value);
        try reflection.set(bool, instance, .{ .name = "nohref" }, value);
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

    /// Extended attributes: [CEReactions], [ReflectSetter], [Stringifier]
    pub const get_href = mixins.HTMLHyperlinkElementUtils.get_href;
    pub const set_href = mixins.HTMLHyperlinkElementUtils.set_href;

    /// Extended attributes: [CEReactions], [Reflect]
    pub const get_target = mixins.HTMLHyperlinkElementUtils.get_target;
    pub const set_target = mixins.HTMLHyperlinkElementUtils.set_target;

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_alt",
        "set_coords",
        "set_shape",
        "set_download",
        "set_ping",
        "set_rel",
        "set_referrerPolicy",
        "set_noHref",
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
        "set_href",
        "set_target",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_alt = true,
        .set_alt = true,
        .get_coords = true,
        .set_coords = true,
        .get_shape = true,
        .set_shape = true,
        .get_download = true,
        .set_download = true,
        .get_ping = true,
        .set_ping = true,
        .get_rel = true,
        .set_rel = true,
        .get_relList = true,
        .set_relList = true,
        .get_referrerPolicy = @hasDecl(HTMLAreaElementImpl, "get_referrerPolicy"),
        .set_referrerPolicy = @hasDecl(HTMLAreaElementImpl, "set_referrerPolicy"),
        .get_noHref = true,
        .set_noHref = true,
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
        .get_href = mixins.HTMLHyperlinkElementUtils.implemented.get_href,
        .set_href = mixins.HTMLHyperlinkElementUtils.implemented.set_href,
        .get_target = mixins.HTMLHyperlinkElementUtils.implemented.get_target,
        .set_target = mixins.HTMLHyperlinkElementUtils.implemented.set_target,
        .call_constructor = @hasDecl(HTMLAreaElementImpl, "call_constructor"),
    };
};
