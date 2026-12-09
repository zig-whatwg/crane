//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLLinkElementImpl = @import("impls").HTMLLinkElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
const LinkStyle = @import("mixins").LinkStyle;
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
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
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

pub const HTMLLinkElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLLinkElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{
            LinkStyle,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLLinkElement", implemented, .{
            .{ "href", "get_href", "set_href" },
            .{ "crossOrigin", "get_crossOrigin", "set_crossOrigin" },
            .{ "rel", "get_rel", "set_rel" },
            .{ "as", "get_as", "set_as" },
            .{ "relList", "get_relList", "set_relList" },
            .{ "media", "get_media", "set_media" },
            .{ "integrity", "get_integrity", "set_integrity" },
            .{ "hreflang", "get_hreflang", "set_hreflang" },
            .{ "type", "get_type", "set_type" },
            .{ "sizes", "get_sizes", "set_sizes" },
            .{ "imageSrcset", "get_imageSrcset", "set_imageSrcset" },
            .{ "imageSizes", "get_imageSizes", "set_imageSizes" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "blocking", "get_blocking", "set_blocking" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "fetchPriority", "get_fetchPriority", "set_fetchPriority" },
            .{ "charset", "get_charset", "set_charset" },
            .{ "rev", "get_rev", "set_rev" },
            .{ "target", "get_target", "set_target" },
            .{ "sheet", "get_sheet", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "relList",
            "sizes",
            "blocking",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_relList, .{ "relList", "value" } },
            .{ implemented.get_sizes, .{ "sizes", "value" } },
            .{ implemented.get_blocking, .{ "blocking", "value" } },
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
        pub const eager_properties = webidl.exposure.attributes("HTMLLinkElement", implemented, .{
            .{ "href", "get_href", "set_href" },
            .{ "crossOrigin", "get_crossOrigin", "set_crossOrigin" },
            .{ "rel", "get_rel", "set_rel" },
            .{ "as", "get_as", "set_as" },
            .{ "relList", "get_relList", "set_relList" },
            .{ "media", "get_media", "set_media" },
            .{ "integrity", "get_integrity", "set_integrity" },
            .{ "hreflang", "get_hreflang", "set_hreflang" },
            .{ "type", "get_type", "set_type" },
            .{ "sizes", "get_sizes", "set_sizes" },
            .{ "imageSrcset", "get_imageSrcset", "set_imageSrcset" },
            .{ "imageSizes", "get_imageSizes", "set_imageSizes" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "blocking", "get_blocking", "set_blocking" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "fetchPriority", "get_fetchPriority", "set_fetchPriority" },
            .{ "charset", "get_charset", "set_charset" },
            .{ "rev", "get_rev", "set_rev" },
            .{ "target", "get_target", "set_target" },
            .{ "sheet", "get_sheet", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLLinkElement", implemented, .{});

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
            cached_sizes: ?*runtime.Instance = null,
            cached_blocking: ?*runtime.Instance = null,
            _internal: ?*HTMLLinkElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_as = if (implemented.get_as) &get_as else null,
        .get_blocking = if (implemented.get_blocking) &get_blocking else null,
        .get_charset = if (implemented.get_charset) &get_charset else null,
        .get_crossOrigin = if (implemented.get_crossOrigin) &get_crossOrigin else null,
        .get_disabled = if (implemented.get_disabled) &get_disabled else null,
        .get_fetchPriority = if (implemented.get_fetchPriority) &get_fetchPriority else null,
        .get_href = if (implemented.get_href) &get_href else null,
        .get_hreflang = if (implemented.get_hreflang) &get_hreflang else null,
        .get_imageSizes = if (implemented.get_imageSizes) &get_imageSizes else null,
        .get_imageSrcset = if (implemented.get_imageSrcset) &get_imageSrcset else null,
        .get_integrity = if (implemented.get_integrity) &get_integrity else null,
        .get_media = if (implemented.get_media) &get_media else null,
        .get_referrerPolicy = if (implemented.get_referrerPolicy) &get_referrerPolicy else null,
        .get_rel = if (implemented.get_rel) &get_rel else null,
        .get_relList = if (implemented.get_relList) &get_relList else null,
        .get_rev = if (implemented.get_rev) &get_rev else null,
        .get_sheet = if (implemented.get_sheet) &get_sheet else null,
        .get_sizes = if (implemented.get_sizes) &get_sizes else null,
        .get_target = if (implemented.get_target) &get_target else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_as = if (implemented.set_as) &set_as else null,
        .set_blocking = if (implemented.set_blocking) &set_blocking else null,
        .set_charset = if (implemented.set_charset) &set_charset else null,
        .set_crossOrigin = if (implemented.set_crossOrigin) &set_crossOrigin else null,
        .set_disabled = if (implemented.set_disabled) &set_disabled else null,
        .set_fetchPriority = if (implemented.set_fetchPriority) &set_fetchPriority else null,
        .set_href = if (implemented.set_href) &set_href else null,
        .set_hreflang = if (implemented.set_hreflang) &set_hreflang else null,
        .set_imageSizes = if (implemented.set_imageSizes) &set_imageSizes else null,
        .set_imageSrcset = if (implemented.set_imageSrcset) &set_imageSrcset else null,
        .set_integrity = if (implemented.set_integrity) &set_integrity else null,
        .set_media = if (implemented.set_media) &set_media else null,
        .set_referrerPolicy = if (implemented.set_referrerPolicy) &set_referrerPolicy else null,
        .set_rel = if (implemented.set_rel) &set_rel else null,
        .set_relList = if (implemented.set_relList) &set_relList else null,
        .set_rev = if (implemented.set_rev) &set_rev else null,
        .set_sizes = if (implemented.set_sizes) &set_sizes else null,
        .set_target = if (implemented.set_target) &set_target else null,
        .set_type = if (implemented.set_type) &set_type else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLLinkElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLLinkElementImpl, "init") and @hasDecl(HTMLLinkElementImpl, "initOwn")) @compileError("HTMLLinkElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLLinkElementImpl, "init")) return HTMLLinkElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLLinkElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLLinkElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLLinkElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLLinkElementImpl, "construction_args")) {
            inline for (HTMLLinkElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLLinkElementImpl, "deinit") and @hasDecl(HTMLLinkElementImpl, "deinitOwn")) @compileError("HTMLLinkElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(HTMLLinkElementImpl, "deinit")) return HTMLLinkElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLLinkElementImpl, "deinitOwn")) HTMLLinkElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLLinkElement")) {
            if (comptime @hasDecl(impls.HTMLLinkElement, "installHooks")) impls.HTMLLinkElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLLinkElementImpl declares no call_constructor: HTMLLinkElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLLinkElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLLinkElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLLinkElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_href(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_href")) return try HTMLLinkElementImpl.get_href(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "href", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_href(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_href")) return try HTMLLinkElementImpl.set_href(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "href", .url = true }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_crossOrigin(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_crossOrigin) @compileError("HTMLLinkElementImpl declares no get_crossOrigin: HTMLLinkElement.crossOrigin is not implemented");
        return try HTMLLinkElementImpl.get_crossOrigin(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_crossOrigin(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_crossOrigin) @compileError("HTMLLinkElementImpl declares no set_crossOrigin: HTMLLinkElement.crossOrigin is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLLinkElementImpl.set_crossOrigin(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_rel(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_rel")) return try HTMLLinkElementImpl.get_rel(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "rel" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_rel(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_rel")) return try HTMLLinkElementImpl.set_rel(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "rel" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_as(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_as) @compileError("HTMLLinkElementImpl declares no get_as: HTMLLinkElement.as is not implemented");
        return try HTMLLinkElementImpl.get_as(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_as(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_as) @compileError("HTMLLinkElementImpl declares no set_as: HTMLLinkElement.as is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLLinkElementImpl.set_as(instance, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect="rel"]
    pub fn get_relList(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_relList) |cached| {
            return cached;
        }
        const value = if (comptime @hasDecl(HTMLLinkElementImpl, "get_relList")) try HTMLLinkElementImpl.get_relList(instance) else try reflection.get(*runtime.Instance, instance, .{ .name = "rel" });
        try @import("dom").same_object_cache.made(instance, value, "relList", @as(@import("dom").same_object_cache.Made, if (comptime @hasDecl(HTMLLinkElementImpl, "get_relList")) .impl_keeps else .per_miss));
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

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_media(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_media")) return try HTMLLinkElementImpl.get_media(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "media" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_media(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_media")) return try HTMLLinkElementImpl.set_media(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "media" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_integrity(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_integrity")) return try HTMLLinkElementImpl.get_integrity(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "integrity" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_integrity(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_integrity")) return try HTMLLinkElementImpl.set_integrity(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "integrity" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_hreflang(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_hreflang")) return try HTMLLinkElementImpl.get_hreflang(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "hreflang" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_hreflang(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_hreflang")) return try HTMLLinkElementImpl.set_hreflang(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "hreflang" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_type")) return try HTMLLinkElementImpl.get_type(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "type" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_type(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_type")) return try HTMLLinkElementImpl.set_type(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "type" }, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect]
    pub fn get_sizes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_sizes) |cached| {
            return cached;
        }
        const value = if (comptime @hasDecl(HTMLLinkElementImpl, "get_sizes")) try HTMLLinkElementImpl.get_sizes(instance) else try reflection.get(*runtime.Instance, instance, .{ .name = "sizes" });
        try @import("dom").same_object_cache.made(instance, value, "sizes", @as(@import("dom").same_object_cache.Made, if (comptime @hasDecl(HTMLLinkElementImpl, "get_sizes")) .impl_keeps else .per_miss));
        state.own.cached_sizes = value;
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect]
    pub fn set_sizes(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'sizes' forwards to 'value' on the attribute's value
        const target = try get_sizes(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "value", value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_imageSrcset(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_imageSrcset")) return try HTMLLinkElementImpl.get_imageSrcset(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "imagesrcset" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_imageSrcset(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_imageSrcset")) return try HTMLLinkElementImpl.set_imageSrcset(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "imagesrcset" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_imageSizes(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_imageSizes")) return try HTMLLinkElementImpl.get_imageSizes(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "imagesizes" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_imageSizes(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_imageSizes")) return try HTMLLinkElementImpl.set_imageSizes(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "imagesizes" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_referrerPolicy) @compileError("HTMLLinkElementImpl declares no get_referrerPolicy: HTMLLinkElement.referrerPolicy is not implemented");
        return try HTMLLinkElementImpl.get_referrerPolicy(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_referrerPolicy) @compileError("HTMLLinkElementImpl declares no set_referrerPolicy: HTMLLinkElement.referrerPolicy is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLLinkElementImpl.set_referrerPolicy(instance, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect]
    pub fn get_blocking(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_blocking) |cached| {
            return cached;
        }
        const value = if (comptime @hasDecl(HTMLLinkElementImpl, "get_blocking")) try HTMLLinkElementImpl.get_blocking(instance) else try reflection.get(*runtime.Instance, instance, .{ .name = "blocking" });
        try @import("dom").same_object_cache.made(instance, value, "blocking", @as(@import("dom").same_object_cache.Made, if (comptime @hasDecl(HTMLLinkElementImpl, "get_blocking")) .impl_keeps else .per_miss));
        state.own.cached_blocking = value;
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect]
    pub fn set_blocking(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'blocking' forwards to 'value' on the attribute's value
        const target = try get_blocking(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "value", value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_disabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_disabled")) return try HTMLLinkElementImpl.get_disabled(instance);
        return try reflection.get(bool, instance, .{ .name = "disabled" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_disabled(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_disabled")) return try HTMLLinkElementImpl.set_disabled(instance, value);
        try reflection.set(bool, instance, .{ .name = "disabled" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_fetchPriority(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_fetchPriority) @compileError("HTMLLinkElementImpl declares no get_fetchPriority: HTMLLinkElement.fetchPriority is not implemented");
        return try HTMLLinkElementImpl.get_fetchPriority(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_fetchPriority(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_fetchPriority) @compileError("HTMLLinkElementImpl declares no set_fetchPriority: HTMLLinkElement.fetchPriority is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLLinkElementImpl.set_fetchPriority(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_charset(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_charset")) return try HTMLLinkElementImpl.get_charset(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "charset" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_charset(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_charset")) return try HTMLLinkElementImpl.set_charset(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "charset" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_rev(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_rev")) return try HTMLLinkElementImpl.get_rev(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "rev" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_rev(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_rev")) return try HTMLLinkElementImpl.set_rev(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "rev" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_target(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLLinkElementImpl, "get_target")) return try HTMLLinkElementImpl.get_target(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "target" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_target(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLLinkElementImpl, "set_target")) return try HTMLLinkElementImpl.set_target(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "target" }, value);
    }

    pub const get_sheet = mixins.LinkStyle.get_sheet;

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_href",
        "set_crossOrigin",
        "set_rel",
        "set_as",
        "set_media",
        "set_integrity",
        "set_hreflang",
        "set_type",
        "set_imageSrcset",
        "set_imageSizes",
        "set_referrerPolicy",
        "set_disabled",
        "set_fetchPriority",
        "set_charset",
        "set_rev",
        "set_target",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_href = true,
        .set_href = true,
        .get_crossOrigin = @hasDecl(HTMLLinkElementImpl, "get_crossOrigin"),
        .set_crossOrigin = @hasDecl(HTMLLinkElementImpl, "set_crossOrigin"),
        .get_rel = true,
        .set_rel = true,
        .get_as = @hasDecl(HTMLLinkElementImpl, "get_as"),
        .set_as = @hasDecl(HTMLLinkElementImpl, "set_as"),
        .get_relList = true,
        .set_relList = true,
        .get_media = true,
        .set_media = true,
        .get_integrity = true,
        .set_integrity = true,
        .get_hreflang = true,
        .set_hreflang = true,
        .get_type = true,
        .set_type = true,
        .get_sizes = true,
        .set_sizes = true,
        .get_imageSrcset = true,
        .set_imageSrcset = true,
        .get_imageSizes = true,
        .set_imageSizes = true,
        .get_referrerPolicy = @hasDecl(HTMLLinkElementImpl, "get_referrerPolicy"),
        .set_referrerPolicy = @hasDecl(HTMLLinkElementImpl, "set_referrerPolicy"),
        .get_blocking = true,
        .set_blocking = true,
        .get_disabled = true,
        .set_disabled = true,
        .get_fetchPriority = @hasDecl(HTMLLinkElementImpl, "get_fetchPriority"),
        .set_fetchPriority = @hasDecl(HTMLLinkElementImpl, "set_fetchPriority"),
        .get_charset = true,
        .set_charset = true,
        .get_rev = true,
        .set_rev = true,
        .get_target = true,
        .set_target = true,
        .get_sheet = mixins.LinkStyle.implemented.get_sheet,
        .call_constructor = @hasDecl(HTMLLinkElementImpl, "call_constructor"),
    };
};
