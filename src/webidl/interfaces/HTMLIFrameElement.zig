//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLIFrameElementImpl = @import("impls").HTMLIFrameElement;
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
const PermissionsPolicy = @import("interfaces").PermissionsPolicy;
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
const WindowProxy = @import("typedefs").WindowProxy;
const SpatialNavigationDirection = @import("enums").SpatialNavigationDirection;
const StylePropertyMap = @import("interfaces").StylePropertyMap;
const TrustedHTML = @import("interfaces").TrustedHTML;
const ShadowRoot = @import("interfaces").ShadowRoot;
const Attr = @import("interfaces").Attr;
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

pub const HTMLIFrameElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLIFrameElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLIFrameElement", implemented, .{
            .{ "src", "get_src", "set_src" },
            .{ "srcdoc", "get_srcdoc", "set_srcdoc" },
            .{ "name", "get_name", "set_name" },
            .{ "sandbox", "get_sandbox", "set_sandbox" },
            .{ "allow", "get_allow", "set_allow" },
            .{ "allowFullscreen", "get_allowFullscreen", "set_allowFullscreen" },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "loading", "get_loading", "set_loading" },
            .{ "contentDocument", "get_contentDocument", null },
            .{ "contentWindow", "get_contentWindow", null },
            .{ "credentialless", "get_credentialless", "set_credentialless" },
            .{ "connectionAllowlist", "get_connectionAllowlist", "set_connectionAllowlist" },
            .{ "csp", "get_csp", "set_csp" },
            .{ "align", "get_align", "set_align" },
            .{ "scrolling", "get_scrolling", "set_scrolling" },
            .{ "frameBorder", "get_frameBorder", "set_frameBorder" },
            .{ "longDesc", "get_longDesc", "set_longDesc" },
            .{ "marginHeight", "get_marginHeight", "set_marginHeight" },
            .{ "marginWidth", "get_marginWidth", "set_marginWidth" },
            .{ "permissionsPolicy", "get_permissionsPolicy", null },
            .{ "privateToken", "get_privateToken", "set_privateToken" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "sandbox",
            "permissionsPolicy",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_sandbox, .{ "sandbox", "value" } },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getSVGDocument", "call_getSVGDocument", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getSVGDocument",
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
        pub const eager_properties = webidl.exposure.attributes("HTMLIFrameElement", implemented, .{
            .{ "src", "get_src", "set_src" },
            .{ "srcdoc", "get_srcdoc", "set_srcdoc" },
            .{ "name", "get_name", "set_name" },
            .{ "sandbox", "get_sandbox", "set_sandbox" },
            .{ "allow", "get_allow", "set_allow" },
            .{ "allowFullscreen", "get_allowFullscreen", "set_allowFullscreen" },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "loading", "get_loading", "set_loading" },
            .{ "contentDocument", "get_contentDocument", null },
            .{ "contentWindow", "get_contentWindow", null },
            .{ "credentialless", "get_credentialless", "set_credentialless" },
            .{ "connectionAllowlist", "get_connectionAllowlist", "set_connectionAllowlist" },
            .{ "csp", "get_csp", "set_csp" },
            .{ "align", "get_align", "set_align" },
            .{ "scrolling", "get_scrolling", "set_scrolling" },
            .{ "frameBorder", "get_frameBorder", "set_frameBorder" },
            .{ "longDesc", "get_longDesc", "set_longDesc" },
            .{ "marginHeight", "get_marginHeight", "set_marginHeight" },
            .{ "marginWidth", "get_marginWidth", "set_marginWidth" },
            .{ "permissionsPolicy", "get_permissionsPolicy", null },
            .{ "privateToken", "get_privateToken", "set_privateToken" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLIFrameElement", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "privateToken",
        };
    };

    /// HTML 3.2.3 [HTMLConstructor]: the constructor's steps are HTML's "HTML
    /// element constructors" - the binding runs them with
    /// engine.HostHooks.htmlConstructor.
    pub const html_constructor = true;

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_sandbox: ?*runtime.Instance = null,
            cached_permissionsPolicy: ?*runtime.Instance = null,
            _internal: ?*HTMLIFrameElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_align = if (implemented.get_align) &get_align else null,
        .get_allow = if (implemented.get_allow) &get_allow else null,
        .get_allowFullscreen = if (implemented.get_allowFullscreen) &get_allowFullscreen else null,
        .get_connectionAllowlist = if (implemented.get_connectionAllowlist) &get_connectionAllowlist else null,
        .get_contentDocument = if (implemented.get_contentDocument) &get_contentDocument else null,
        .get_contentWindow = if (implemented.get_contentWindow) &get_contentWindow else null,
        .get_credentialless = if (implemented.get_credentialless) &get_credentialless else null,
        .get_csp = if (implemented.get_csp) &get_csp else null,
        .get_frameBorder = if (implemented.get_frameBorder) &get_frameBorder else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_loading = if (implemented.get_loading) &get_loading else null,
        .get_longDesc = if (implemented.get_longDesc) &get_longDesc else null,
        .get_marginHeight = if (implemented.get_marginHeight) &get_marginHeight else null,
        .get_marginWidth = if (implemented.get_marginWidth) &get_marginWidth else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_permissionsPolicy = if (implemented.get_permissionsPolicy) &get_permissionsPolicy else null,
        .get_privateToken = if (implemented.get_privateToken) &get_privateToken else null,
        .get_referrerPolicy = if (implemented.get_referrerPolicy) &get_referrerPolicy else null,
        .get_sandbox = if (implemented.get_sandbox) &get_sandbox else null,
        .get_scrolling = if (implemented.get_scrolling) &get_scrolling else null,
        .get_src = if (implemented.get_src) &get_src else null,
        .get_srcdoc = if (implemented.get_srcdoc) &get_srcdoc else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_align = if (implemented.set_align) &set_align else null,
        .set_allow = if (implemented.set_allow) &set_allow else null,
        .set_allowFullscreen = if (implemented.set_allowFullscreen) &set_allowFullscreen else null,
        .set_connectionAllowlist = if (implemented.set_connectionAllowlist) &set_connectionAllowlist else null,
        .set_credentialless = if (implemented.set_credentialless) &set_credentialless else null,
        .set_csp = if (implemented.set_csp) &set_csp else null,
        .set_frameBorder = if (implemented.set_frameBorder) &set_frameBorder else null,
        .set_height = if (implemented.set_height) &set_height else null,
        .set_loading = if (implemented.set_loading) &set_loading else null,
        .set_longDesc = if (implemented.set_longDesc) &set_longDesc else null,
        .set_marginHeight = if (implemented.set_marginHeight) &set_marginHeight else null,
        .set_marginWidth = if (implemented.set_marginWidth) &set_marginWidth else null,
        .set_name = if (implemented.set_name) &set_name else null,
        .set_privateToken = if (implemented.set_privateToken) &set_privateToken else null,
        .set_referrerPolicy = if (implemented.set_referrerPolicy) &set_referrerPolicy else null,
        .set_sandbox = if (implemented.set_sandbox) &set_sandbox else null,
        .set_scrolling = if (implemented.set_scrolling) &set_scrolling else null,
        .set_src = if (implemented.set_src) &set_src else null,
        .set_srcdoc = if (implemented.set_srcdoc) &set_srcdoc else null,
        .set_width = if (implemented.set_width) &set_width else null,

        .call_getSVGDocument = if (implemented.call_getSVGDocument) &call_getSVGDocument else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLIFrameElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLIFrameElementImpl, "init") and @hasDecl(HTMLIFrameElementImpl, "initOwn")) @compileError("HTMLIFrameElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLIFrameElementImpl, "init")) return HTMLIFrameElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLIFrameElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLIFrameElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLIFrameElementImpl, "construction_args")) {
            inline for (HTMLIFrameElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLIFrameElementImpl, "deinit") and @hasDecl(HTMLIFrameElementImpl, "deinitOwn")) @compileError("HTMLIFrameElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(HTMLIFrameElementImpl, "deinit")) return HTMLIFrameElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLIFrameElementImpl, "deinitOwn")) HTMLIFrameElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLIFrameElement")) {
            if (comptime @hasDecl(impls.HTMLIFrameElement, "installHooks")) impls.HTMLIFrameElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLIFrameElementImpl declares no call_constructor: HTMLIFrameElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLIFrameElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLIFrameElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLIFrameElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_src(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_src")) return try HTMLIFrameElementImpl.get_src(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "src", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_src(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_src")) return try HTMLIFrameElementImpl.set_src(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "src", .url = true }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_srcdoc(instance: *runtime.Instance) anyerror!DOMString {
        if (comptime !implemented.get_srcdoc) @compileError("HTMLIFrameElementImpl declares no get_srcdoc: HTMLIFrameElement.srcdoc is not implemented");
        return try HTMLIFrameElementImpl.get_srcdoc(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_srcdoc(instance: *runtime.Instance, value: typedefs.TrustedHTMLOrDOMString) anyerror!void {
        if (comptime !implemented.set_srcdoc) @compileError("HTMLIFrameElementImpl declares no set_srcdoc: HTMLIFrameElement.srcdoc is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLIFrameElementImpl.set_srcdoc(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_name")) return try HTMLIFrameElementImpl.get_name(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "name" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_name")) return try HTMLIFrameElementImpl.set_name(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "name" }, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect]
    pub fn get_sandbox(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_sandbox) |cached| {
            return cached;
        }
        const value = if (comptime @hasDecl(HTMLIFrameElementImpl, "get_sandbox")) try HTMLIFrameElementImpl.get_sandbox(instance) else try reflection.get(*runtime.Instance, instance, .{ .name = "sandbox" });
        try @import("dom").same_object_cache.made(instance, value, "sandbox", .per_miss);
        state.own.cached_sandbox = value;
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect]
    pub fn set_sandbox(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'sandbox' forwards to 'value' on the attribute's value
        const target = try get_sandbox(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "value", value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_allow(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_allow")) return try HTMLIFrameElementImpl.get_allow(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "allow" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_allow(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_allow")) return try HTMLIFrameElementImpl.set_allow(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "allow" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_allowFullscreen(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_allowFullscreen")) return try HTMLIFrameElementImpl.get_allowFullscreen(instance);
        return try reflection.get(bool, instance, .{ .name = "allowfullscreen" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_allowFullscreen(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_allowFullscreen")) return try HTMLIFrameElementImpl.set_allowFullscreen(instance, value);
        try reflection.set(bool, instance, .{ .name = "allowfullscreen" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_width(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_width")) return try HTMLIFrameElementImpl.get_width(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "width" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_width(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_width")) return try HTMLIFrameElementImpl.set_width(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "width" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_height(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_height")) return try HTMLIFrameElementImpl.get_height(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "height" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_height(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_height")) return try HTMLIFrameElementImpl.set_height(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "height" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_referrerPolicy) @compileError("HTMLIFrameElementImpl declares no get_referrerPolicy: HTMLIFrameElement.referrerPolicy is not implemented");
        return try HTMLIFrameElementImpl.get_referrerPolicy(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_referrerPolicy) @compileError("HTMLIFrameElementImpl declares no set_referrerPolicy: HTMLIFrameElement.referrerPolicy is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLIFrameElementImpl.set_referrerPolicy(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_loading(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_loading) @compileError("HTMLIFrameElementImpl declares no get_loading: HTMLIFrameElement.loading is not implemented");
        return try HTMLIFrameElementImpl.get_loading(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_loading(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_loading) @compileError("HTMLIFrameElementImpl declares no set_loading: HTMLIFrameElement.loading is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLIFrameElementImpl.set_loading(instance, value);
    }

    pub fn get_contentDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_contentDocument) @compileError("HTMLIFrameElementImpl declares no get_contentDocument: HTMLIFrameElement.contentDocument is not implemented");
        return try HTMLIFrameElementImpl.get_contentDocument(instance);
    }

    pub fn get_contentWindow(instance: *runtime.Instance) anyerror!?WindowProxy {
        if (comptime !implemented.get_contentWindow) @compileError("HTMLIFrameElementImpl declares no get_contentWindow: HTMLIFrameElement.contentWindow is not implemented");
        return try HTMLIFrameElementImpl.get_contentWindow(instance);
    }

    pub fn get_credentialless(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_credentialless) @compileError("HTMLIFrameElementImpl declares no get_credentialless: HTMLIFrameElement.credentialless is not implemented");
        return try HTMLIFrameElementImpl.get_credentialless(instance);
    }

    pub fn set_credentialless(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_credentialless) @compileError("HTMLIFrameElementImpl declares no set_credentialless: HTMLIFrameElement.credentialless is not implemented");
        try HTMLIFrameElementImpl.set_credentialless(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_connectionAllowlist(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_connectionAllowlist) @compileError("HTMLIFrameElementImpl declares no get_connectionAllowlist: HTMLIFrameElement.connectionAllowlist is not implemented");
        return try HTMLIFrameElementImpl.get_connectionAllowlist(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_connectionAllowlist(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_connectionAllowlist) @compileError("HTMLIFrameElementImpl declares no set_connectionAllowlist: HTMLIFrameElement.connectionAllowlist is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLIFrameElementImpl.set_connectionAllowlist(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_csp(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_csp) @compileError("HTMLIFrameElementImpl declares no get_csp: HTMLIFrameElement.csp is not implemented");
        return try HTMLIFrameElementImpl.get_csp(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_csp(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_csp) @compileError("HTMLIFrameElementImpl declares no set_csp: HTMLIFrameElement.csp is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLIFrameElementImpl.set_csp(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_align(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_align")) return try HTMLIFrameElementImpl.get_align(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "align" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_align(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_align")) return try HTMLIFrameElementImpl.set_align(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "align" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_scrolling(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_scrolling")) return try HTMLIFrameElementImpl.get_scrolling(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "scrolling" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_scrolling(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_scrolling")) return try HTMLIFrameElementImpl.set_scrolling(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "scrolling" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_frameBorder(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_frameBorder")) return try HTMLIFrameElementImpl.get_frameBorder(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "frameborder" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_frameBorder(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_frameBorder")) return try HTMLIFrameElementImpl.set_frameBorder(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "frameborder" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_longDesc(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_longDesc")) return try HTMLIFrameElementImpl.get_longDesc(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "longdesc", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_longDesc(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_longDesc")) return try HTMLIFrameElementImpl.set_longDesc(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "longdesc", .url = true }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_marginHeight(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_marginHeight")) return try HTMLIFrameElementImpl.get_marginHeight(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "marginheight" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_marginHeight(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_marginHeight")) return try HTMLIFrameElementImpl.set_marginHeight(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "marginheight" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_marginWidth(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLIFrameElementImpl, "get_marginWidth")) return try HTMLIFrameElementImpl.get_marginWidth(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "marginwidth" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_marginWidth(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLIFrameElementImpl, "set_marginWidth")) return try HTMLIFrameElementImpl.set_marginWidth(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "marginwidth" }, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_permissionsPolicy(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_permissionsPolicy) @compileError("HTMLIFrameElementImpl declares no get_permissionsPolicy: HTMLIFrameElement.permissionsPolicy is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_permissionsPolicy) |cached| {
            return cached;
        }
        const value = try HTMLIFrameElementImpl.get_permissionsPolicy(instance);
        try @import("dom").same_object_cache.made(instance, value, "permissionsPolicy", .impl_keeps);
        state.own.cached_permissionsPolicy = value;
        return value;
    }

    /// Extended attributes: [SecureContext]
    pub fn get_privateToken(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_privateToken) @compileError("HTMLIFrameElementImpl declares no get_privateToken: HTMLIFrameElement.privateToken is not implemented");
        return try HTMLIFrameElementImpl.get_privateToken(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn set_privateToken(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_privateToken) @compileError("HTMLIFrameElementImpl declares no set_privateToken: HTMLIFrameElement.privateToken is not implemented");
        try HTMLIFrameElementImpl.set_privateToken(instance, value);
    }

    pub fn call_getSVGDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getSVGDocument) @compileError("HTMLIFrameElementImpl declares no call_getSVGDocument: HTMLIFrameElement.getSVGDocument is not implemented");
        return try HTMLIFrameElementImpl.call_getSVGDocument(instance);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_marginHeight", 0b1 },
        .{ "set_marginWidth", 0b1 },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_src",
        "set_srcdoc",
        "set_name",
        "set_allow",
        "set_allowFullscreen",
        "set_width",
        "set_height",
        "set_referrerPolicy",
        "set_loading",
        "set_connectionAllowlist",
        "set_csp",
        "set_align",
        "set_scrolling",
        "set_frameBorder",
        "set_longDesc",
        "set_marginHeight",
        "set_marginWidth",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_src = true,
        .set_src = true,
        .get_srcdoc = @hasDecl(HTMLIFrameElementImpl, "get_srcdoc"),
        .set_srcdoc = @hasDecl(HTMLIFrameElementImpl, "set_srcdoc"),
        .get_name = true,
        .set_name = true,
        .get_sandbox = true,
        .set_sandbox = true,
        .get_allow = true,
        .set_allow = true,
        .get_allowFullscreen = true,
        .set_allowFullscreen = true,
        .get_width = true,
        .set_width = true,
        .get_height = true,
        .set_height = true,
        .get_referrerPolicy = @hasDecl(HTMLIFrameElementImpl, "get_referrerPolicy"),
        .set_referrerPolicy = @hasDecl(HTMLIFrameElementImpl, "set_referrerPolicy"),
        .get_loading = @hasDecl(HTMLIFrameElementImpl, "get_loading"),
        .set_loading = @hasDecl(HTMLIFrameElementImpl, "set_loading"),
        .get_contentDocument = @hasDecl(HTMLIFrameElementImpl, "get_contentDocument"),
        .get_contentWindow = @hasDecl(HTMLIFrameElementImpl, "get_contentWindow"),
        .get_credentialless = @hasDecl(HTMLIFrameElementImpl, "get_credentialless"),
        .set_credentialless = @hasDecl(HTMLIFrameElementImpl, "set_credentialless"),
        .get_connectionAllowlist = false, // HTMLIFrameElementImpl.get_connectionAllowlist is a NotImplemented stub
        .set_connectionAllowlist = false, // HTMLIFrameElementImpl.set_connectionAllowlist is a NotImplemented stub
        .get_csp = @hasDecl(HTMLIFrameElementImpl, "get_csp"),
        .set_csp = @hasDecl(HTMLIFrameElementImpl, "set_csp"),
        .get_align = true,
        .set_align = true,
        .get_scrolling = true,
        .set_scrolling = true,
        .get_frameBorder = true,
        .set_frameBorder = true,
        .get_longDesc = true,
        .set_longDesc = true,
        .get_marginHeight = true,
        .set_marginHeight = true,
        .get_marginWidth = true,
        .set_marginWidth = true,
        .get_permissionsPolicy = false, // HTMLIFrameElementImpl.get_permissionsPolicy is a NotImplemented stub
        .get_privateToken = @hasDecl(HTMLIFrameElementImpl, "get_privateToken"),
        .set_privateToken = @hasDecl(HTMLIFrameElementImpl, "set_privateToken"),
        .call_getSVGDocument = @hasDecl(HTMLIFrameElementImpl, "call_getSVGDocument"),
        .call_constructor = @hasDecl(HTMLIFrameElementImpl, "call_constructor"),
    };
};
