//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLScriptElementImpl = @import("impls").HTMLScriptElement;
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
const TrustedScriptURL = @import("interfaces").TrustedScriptURL;
const ViewTransition = @import("interfaces").ViewTransition;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const UnrestrictedDoubleOrKeyframeAnimationOptions = @import("typedefs").UnrestrictedDoubleOrKeyframeAnimationOptions;
const SpatialNavigationDirection = @import("enums").SpatialNavigationDirection;
const StylePropertyMap = @import("interfaces").StylePropertyMap;
const ShadowRoot = @import("interfaces").ShadowRoot;
const TrustedScript = @import("interfaces").TrustedScript;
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

pub const HTMLScriptElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLScriptElement";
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
        pub const properties = webidl.exposure.attributes("HTMLScriptElement", implemented, .{
            .{ "type", "get_type", "set_type" },
            .{ "src", "get_src", "set_src" },
            .{ "noModule", "get_noModule", "set_noModule" },
            .{ "async", "get_async", "set_async" },
            .{ "defer", "get_defer", "set_defer" },
            .{ "blocking", "get_blocking", "set_blocking" },
            .{ "crossOrigin", "get_crossOrigin", "set_crossOrigin" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "integrity", "get_integrity", "set_integrity" },
            .{ "fetchPriority", "get_fetchPriority", "set_fetchPriority" },
            .{ "innerText", "get_innerText", "set_innerText" },
            .{ "textContent", "get_textContent", "set_textContent" },
            .{ "text", "get_text", "set_text" },
            .{ "charset", "get_charset", "set_charset" },
            .{ "event", "get_event", "set_event" },
            .{ "htmlFor", "get_htmlFor", "set_htmlFor" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "blocking",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_blocking, .{ "blocking", "value" } },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "supports", "call_static_supports", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "supports",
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
        pub const eager_properties = webidl.exposure.attributes("HTMLScriptElement", implemented, .{
            .{ "type", "get_type", "set_type" },
            .{ "src", "get_src", "set_src" },
            .{ "noModule", "get_noModule", "set_noModule" },
            .{ "async", "get_async", "set_async" },
            .{ "defer", "get_defer", "set_defer" },
            .{ "blocking", "get_blocking", "set_blocking" },
            .{ "crossOrigin", "get_crossOrigin", "set_crossOrigin" },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "integrity", "get_integrity", "set_integrity" },
            .{ "fetchPriority", "get_fetchPriority", "set_fetchPriority" },
            .{ "innerText", "get_innerText", "set_innerText" },
            .{ "textContent", "get_textContent", "set_textContent" },
            .{ "text", "get_text", "set_text" },
            .{ "charset", "get_charset", "set_charset" },
            .{ "event", "get_event", "set_event" },
            .{ "htmlFor", "get_htmlFor", "set_htmlFor" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLScriptElement", implemented, .{});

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
            cached_blocking: ?*runtime.Instance = null,
            _internal: ?*HTMLScriptElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_async = if (implemented.get_async) &get_async else null,
        .get_blocking = if (implemented.get_blocking) &get_blocking else null,
        .get_charset = if (implemented.get_charset) &get_charset else null,
        .get_crossOrigin = if (implemented.get_crossOrigin) &get_crossOrigin else null,
        .get_defer = if (implemented.get_defer) &get_defer else null,
        .get_event = if (implemented.get_event) &get_event else null,
        .get_fetchPriority = if (implemented.get_fetchPriority) &get_fetchPriority else null,
        .get_htmlFor = if (implemented.get_htmlFor) &get_htmlFor else null,
        .get_innerText = if (implemented.get_innerText) &get_innerText else null,
        .get_integrity = if (implemented.get_integrity) &get_integrity else null,
        .get_noModule = if (implemented.get_noModule) &get_noModule else null,
        .get_referrerPolicy = if (implemented.get_referrerPolicy) &get_referrerPolicy else null,
        .get_src = if (implemented.get_src) &get_src else null,
        .get_text = if (implemented.get_text) &get_text else null,
        .get_textContent = if (implemented.get_textContent) &get_textContent else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_async = if (implemented.set_async) &set_async else null,
        .set_blocking = if (implemented.set_blocking) &set_blocking else null,
        .set_charset = if (implemented.set_charset) &set_charset else null,
        .set_crossOrigin = if (implemented.set_crossOrigin) &set_crossOrigin else null,
        .set_defer = if (implemented.set_defer) &set_defer else null,
        .set_event = if (implemented.set_event) &set_event else null,
        .set_fetchPriority = if (implemented.set_fetchPriority) &set_fetchPriority else null,
        .set_htmlFor = if (implemented.set_htmlFor) &set_htmlFor else null,
        .set_innerText = if (implemented.set_innerText) &set_innerText else null,
        .set_integrity = if (implemented.set_integrity) &set_integrity else null,
        .set_noModule = if (implemented.set_noModule) &set_noModule else null,
        .set_referrerPolicy = if (implemented.set_referrerPolicy) &set_referrerPolicy else null,
        .set_src = if (implemented.set_src) &set_src else null,
        .set_text = if (implemented.set_text) &set_text else null,
        .set_textContent = if (implemented.set_textContent) &set_textContent else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLScriptElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLScriptElementImpl, "init") and @hasDecl(HTMLScriptElementImpl, "initOwn")) @compileError("HTMLScriptElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLScriptElementImpl, "init")) return HTMLScriptElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLScriptElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLScriptElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLScriptElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLScriptElementImpl, "construction_args")) {
            inline for (HTMLScriptElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLScriptElementImpl, "deinit") and @hasDecl(HTMLScriptElementImpl, "deinitOwn")) @compileError("HTMLScriptElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(HTMLScriptElementImpl, "deinit")) return HTMLScriptElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLScriptElementImpl, "deinitOwn")) HTMLScriptElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLScriptElement")) {
            if (comptime @hasDecl(impls.HTMLScriptElement, "installHooks")) impls.HTMLScriptElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLScriptElementImpl declares no call_constructor: HTMLScriptElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLScriptElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLScriptElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLScriptElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLScriptElementImpl, "get_type")) return try HTMLScriptElementImpl.get_type(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "type" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_type(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLScriptElementImpl, "set_type")) return try HTMLScriptElementImpl.set_type(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "type" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_src(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_src) @compileError("HTMLScriptElementImpl declares no get_src: HTMLScriptElement.src is not implemented");
        return try HTMLScriptElementImpl.get_src(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_src(instance: *runtime.Instance, value: typedefs.TrustedScriptURLOrUSVString) anyerror!void {
        if (comptime !implemented.set_src) @compileError("HTMLScriptElementImpl declares no set_src: HTMLScriptElement.src is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLScriptElementImpl.set_src(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_noModule(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLScriptElementImpl, "get_noModule")) return try HTMLScriptElementImpl.get_noModule(instance);
        return try reflection.get(bool, instance, .{ .name = "nomodule" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_noModule(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLScriptElementImpl, "set_noModule")) return try HTMLScriptElementImpl.set_noModule(instance, value);
        try reflection.set(bool, instance, .{ .name = "nomodule" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_async(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_async) @compileError("HTMLScriptElementImpl declares no get_async: HTMLScriptElement.async is not implemented");
        return try HTMLScriptElementImpl.get_async(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_async(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_async) @compileError("HTMLScriptElementImpl declares no set_async: HTMLScriptElement.async is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLScriptElementImpl.set_async(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_defer(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLScriptElementImpl, "get_defer")) return try HTMLScriptElementImpl.get_defer(instance);
        return try reflection.get(bool, instance, .{ .name = "defer" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_defer(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLScriptElementImpl, "set_defer")) return try HTMLScriptElementImpl.set_defer(instance, value);
        try reflection.set(bool, instance, .{ .name = "defer" }, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=value], [Reflect]
    pub fn get_blocking(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_blocking) |cached| {
            return cached;
        }
        const value = if (comptime @hasDecl(HTMLScriptElementImpl, "get_blocking")) try HTMLScriptElementImpl.get_blocking(instance) else try reflection.get(*runtime.Instance, instance, .{ .name = "blocking" });
        try @import("dom").same_object_cache.made(instance, value, "blocking", @as(@import("dom").same_object_cache.Made, if (comptime @hasDecl(HTMLScriptElementImpl, "get_blocking")) .impl_keeps else .per_miss));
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

    /// Extended attributes: [CEReactions]
    pub fn get_crossOrigin(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_crossOrigin) @compileError("HTMLScriptElementImpl declares no get_crossOrigin: HTMLScriptElement.crossOrigin is not implemented");
        return try HTMLScriptElementImpl.get_crossOrigin(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_crossOrigin(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_crossOrigin) @compileError("HTMLScriptElementImpl declares no set_crossOrigin: HTMLScriptElement.crossOrigin is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLScriptElementImpl.set_crossOrigin(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_referrerPolicy) @compileError("HTMLScriptElementImpl declares no get_referrerPolicy: HTMLScriptElement.referrerPolicy is not implemented");
        return try HTMLScriptElementImpl.get_referrerPolicy(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_referrerPolicy) @compileError("HTMLScriptElementImpl declares no set_referrerPolicy: HTMLScriptElement.referrerPolicy is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLScriptElementImpl.set_referrerPolicy(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_integrity(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLScriptElementImpl, "get_integrity")) return try HTMLScriptElementImpl.get_integrity(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "integrity" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_integrity(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLScriptElementImpl, "set_integrity")) return try HTMLScriptElementImpl.set_integrity(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "integrity" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_fetchPriority(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_fetchPriority) @compileError("HTMLScriptElementImpl declares no get_fetchPriority: HTMLScriptElement.fetchPriority is not implemented");
        return try HTMLScriptElementImpl.get_fetchPriority(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_fetchPriority(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_fetchPriority) @compileError("HTMLScriptElementImpl declares no set_fetchPriority: HTMLScriptElement.fetchPriority is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLScriptElementImpl.set_fetchPriority(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_innerText(instance: *runtime.Instance) anyerror!DOMString {
        if (comptime !implemented.get_innerText) @compileError("HTMLScriptElementImpl declares no get_innerText: HTMLScriptElement.innerText is not implemented");
        return try HTMLScriptElementImpl.get_innerText(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_innerText(instance: *runtime.Instance, value: typedefs.TrustedScriptOrDOMString) anyerror!void {
        if (comptime !implemented.set_innerText) @compileError("HTMLScriptElementImpl declares no set_innerText: HTMLScriptElement.innerText is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLScriptElementImpl.set_innerText(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_textContent(instance: *runtime.Instance) anyerror!?DOMString {
        if (comptime !implemented.get_textContent) @compileError("HTMLScriptElementImpl declares no get_textContent: HTMLScriptElement.textContent is not implemented");
        return try HTMLScriptElementImpl.get_textContent(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_textContent(instance: *runtime.Instance, value: ?typedefs.TrustedScriptOrDOMString) anyerror!void {
        if (comptime !implemented.set_textContent) @compileError("HTMLScriptElementImpl declares no set_textContent: HTMLScriptElement.textContent is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLScriptElementImpl.set_textContent(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_text(instance: *runtime.Instance) anyerror!DOMString {
        if (comptime !implemented.get_text) @compileError("HTMLScriptElementImpl declares no get_text: HTMLScriptElement.text is not implemented");
        return try HTMLScriptElementImpl.get_text(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_text(instance: *runtime.Instance, value: typedefs.TrustedScriptOrDOMString) anyerror!void {
        if (comptime !implemented.set_text) @compileError("HTMLScriptElementImpl declares no set_text: HTMLScriptElement.text is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLScriptElementImpl.set_text(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_charset(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLScriptElementImpl, "get_charset")) return try HTMLScriptElementImpl.get_charset(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "charset" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_charset(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLScriptElementImpl, "set_charset")) return try HTMLScriptElementImpl.set_charset(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "charset" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_event(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLScriptElementImpl, "get_event")) return try HTMLScriptElementImpl.get_event(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "event" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_event(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLScriptElementImpl, "set_event")) return try HTMLScriptElementImpl.set_event(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "event" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="for"]
    pub fn get_htmlFor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLScriptElementImpl, "get_htmlFor")) return try HTMLScriptElementImpl.get_htmlFor(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "for" });
    }

    /// Extended attributes: [CEReactions], [Reflect="for"]
    pub fn set_htmlFor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLScriptElementImpl, "set_htmlFor")) return try HTMLScriptElementImpl.set_htmlFor(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "for" }, value);
    }

    pub fn call_static_supports(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_static_supports) @compileError("HTMLScriptElementImpl declares no call_static_supports: HTMLScriptElement.supports is not implemented");

        return try HTMLScriptElementImpl.call_static_supports(instance, @"type");
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_innerText", 0b1 },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_type",
        "set_src",
        "set_noModule",
        "set_async",
        "set_defer",
        "set_crossOrigin",
        "set_referrerPolicy",
        "set_integrity",
        "set_fetchPriority",
        "set_innerText",
        "set_textContent",
        "set_text",
        "set_charset",
        "set_event",
        "set_htmlFor",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = true,
        .set_type = true,
        .get_src = @hasDecl(HTMLScriptElementImpl, "get_src"),
        .set_src = @hasDecl(HTMLScriptElementImpl, "set_src"),
        .get_noModule = true,
        .set_noModule = true,
        .get_async = @hasDecl(HTMLScriptElementImpl, "get_async"),
        .set_async = @hasDecl(HTMLScriptElementImpl, "set_async"),
        .get_defer = true,
        .set_defer = true,
        .get_blocking = true,
        .set_blocking = true,
        .get_crossOrigin = @hasDecl(HTMLScriptElementImpl, "get_crossOrigin"),
        .set_crossOrigin = @hasDecl(HTMLScriptElementImpl, "set_crossOrigin"),
        .get_referrerPolicy = @hasDecl(HTMLScriptElementImpl, "get_referrerPolicy"),
        .set_referrerPolicy = @hasDecl(HTMLScriptElementImpl, "set_referrerPolicy"),
        .get_integrity = true,
        .set_integrity = true,
        .get_fetchPriority = @hasDecl(HTMLScriptElementImpl, "get_fetchPriority"),
        .set_fetchPriority = @hasDecl(HTMLScriptElementImpl, "set_fetchPriority"),
        .get_innerText = @hasDecl(HTMLScriptElementImpl, "get_innerText"),
        .set_innerText = @hasDecl(HTMLScriptElementImpl, "set_innerText"),
        .get_textContent = @hasDecl(HTMLScriptElementImpl, "get_textContent"),
        .set_textContent = @hasDecl(HTMLScriptElementImpl, "set_textContent"),
        .get_text = @hasDecl(HTMLScriptElementImpl, "get_text"),
        .set_text = @hasDecl(HTMLScriptElementImpl, "set_text"),
        .get_charset = true,
        .set_charset = true,
        .get_event = true,
        .set_event = true,
        .get_htmlFor = true,
        .set_htmlFor = true,
        .call_static_supports = @hasDecl(HTMLScriptElementImpl, "call_static_supports"),
        .call_constructor = @hasDecl(HTMLScriptElementImpl, "call_constructor"),
    };
};
