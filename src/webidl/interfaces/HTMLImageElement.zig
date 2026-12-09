//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLImageElementImpl = @import("impls").HTMLImageElement;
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

pub const HTMLImageElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLImageElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "LegacyFactoryFunction", .value = .{ .identifier = "Image" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLImageElement", implemented, .{
            .{ "alt", "get_alt", "set_alt" },
            .{ "src", "get_src", "set_src" },
            .{ "srcset", "get_srcset", "set_srcset" },
            .{ "sizes", "get_sizes", "set_sizes" },
            .{ "crossOrigin", "get_crossOrigin", "set_crossOrigin" },
            .{ "useMap", "get_useMap", "set_useMap" },
            .{ "isMap", "get_isMap", "set_isMap" },
            .{ "controls", "get_controls", "set_controls" },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "naturalWidth", "get_naturalWidth", null },
            .{ "naturalHeight", "get_naturalHeight", null },
            .{ "complete", "get_complete", null },
            .{ "currentSrc", "get_currentSrc", null },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "decoding", "get_decoding", "set_decoding" },
            .{ "loading", "get_loading", "set_loading" },
            .{ "fetchPriority", "get_fetchPriority", "set_fetchPriority" },
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "name", "get_name", "set_name" },
            .{ "lowsrc", "get_lowsrc", "set_lowsrc" },
            .{ "align", "get_align", "set_align" },
            .{ "hspace", "get_hspace", "set_hspace" },
            .{ "vspace", "get_vspace", "set_vspace" },
            .{ "longDesc", "get_longDesc", "set_longDesc" },
            .{ "border", "get_border", "set_border" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "decode", "call_decode", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "decode",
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
        pub const eager_properties = webidl.exposure.attributes("HTMLImageElement", implemented, .{
            .{ "alt", "get_alt", "set_alt" },
            .{ "src", "get_src", "set_src" },
            .{ "srcset", "get_srcset", "set_srcset" },
            .{ "sizes", "get_sizes", "set_sizes" },
            .{ "crossOrigin", "get_crossOrigin", "set_crossOrigin" },
            .{ "useMap", "get_useMap", "set_useMap" },
            .{ "isMap", "get_isMap", "set_isMap" },
            .{ "controls", "get_controls", "set_controls" },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "naturalWidth", "get_naturalWidth", null },
            .{ "naturalHeight", "get_naturalHeight", null },
            .{ "complete", "get_complete", null },
            .{ "currentSrc", "get_currentSrc", null },
            .{ "referrerPolicy", "get_referrerPolicy", "set_referrerPolicy" },
            .{ "decoding", "get_decoding", "set_decoding" },
            .{ "loading", "get_loading", "set_loading" },
            .{ "fetchPriority", "get_fetchPriority", "set_fetchPriority" },
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "name", "get_name", "set_name" },
            .{ "lowsrc", "get_lowsrc", "set_lowsrc" },
            .{ "align", "get_align", "set_align" },
            .{ "hspace", "get_hspace", "set_hspace" },
            .{ "vspace", "get_vspace", "set_vspace" },
            .{ "longDesc", "get_longDesc", "set_longDesc" },
            .{ "border", "get_border", "set_border" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLImageElement", implemented, .{});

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
            _internal: ?*HTMLImageElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_align = if (implemented.get_align) &get_align else null,
        .get_alt = if (implemented.get_alt) &get_alt else null,
        .get_border = if (implemented.get_border) &get_border else null,
        .get_complete = if (implemented.get_complete) &get_complete else null,
        .get_controls = if (implemented.get_controls) &get_controls else null,
        .get_crossOrigin = if (implemented.get_crossOrigin) &get_crossOrigin else null,
        .get_currentSrc = if (implemented.get_currentSrc) &get_currentSrc else null,
        .get_decoding = if (implemented.get_decoding) &get_decoding else null,
        .get_fetchPriority = if (implemented.get_fetchPriority) &get_fetchPriority else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_hspace = if (implemented.get_hspace) &get_hspace else null,
        .get_isMap = if (implemented.get_isMap) &get_isMap else null,
        .get_loading = if (implemented.get_loading) &get_loading else null,
        .get_longDesc = if (implemented.get_longDesc) &get_longDesc else null,
        .get_lowsrc = if (implemented.get_lowsrc) &get_lowsrc else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_naturalHeight = if (implemented.get_naturalHeight) &get_naturalHeight else null,
        .get_naturalWidth = if (implemented.get_naturalWidth) &get_naturalWidth else null,
        .get_referrerPolicy = if (implemented.get_referrerPolicy) &get_referrerPolicy else null,
        .get_sizes = if (implemented.get_sizes) &get_sizes else null,
        .get_src = if (implemented.get_src) &get_src else null,
        .get_srcset = if (implemented.get_srcset) &get_srcset else null,
        .get_useMap = if (implemented.get_useMap) &get_useMap else null,
        .get_vspace = if (implemented.get_vspace) &get_vspace else null,
        .get_width = if (implemented.get_width) &get_width else null,
        .get_x = if (implemented.get_x) &get_x else null,
        .get_y = if (implemented.get_y) &get_y else null,

        .set_align = if (implemented.set_align) &set_align else null,
        .set_alt = if (implemented.set_alt) &set_alt else null,
        .set_border = if (implemented.set_border) &set_border else null,
        .set_controls = if (implemented.set_controls) &set_controls else null,
        .set_crossOrigin = if (implemented.set_crossOrigin) &set_crossOrigin else null,
        .set_decoding = if (implemented.set_decoding) &set_decoding else null,
        .set_fetchPriority = if (implemented.set_fetchPriority) &set_fetchPriority else null,
        .set_height = if (implemented.set_height) &set_height else null,
        .set_hspace = if (implemented.set_hspace) &set_hspace else null,
        .set_isMap = if (implemented.set_isMap) &set_isMap else null,
        .set_loading = if (implemented.set_loading) &set_loading else null,
        .set_longDesc = if (implemented.set_longDesc) &set_longDesc else null,
        .set_lowsrc = if (implemented.set_lowsrc) &set_lowsrc else null,
        .set_name = if (implemented.set_name) &set_name else null,
        .set_referrerPolicy = if (implemented.set_referrerPolicy) &set_referrerPolicy else null,
        .set_sizes = if (implemented.set_sizes) &set_sizes else null,
        .set_src = if (implemented.set_src) &set_src else null,
        .set_srcset = if (implemented.set_srcset) &set_srcset else null,
        .set_useMap = if (implemented.set_useMap) &set_useMap else null,
        .set_vspace = if (implemented.set_vspace) &set_vspace else null,
        .set_width = if (implemented.set_width) &set_width else null,

        .call_decode = if (implemented.call_decode) &call_decode else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLImageElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLImageElementImpl, "init") and @hasDecl(HTMLImageElementImpl, "initOwn")) @compileError("HTMLImageElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLImageElementImpl, "init")) return HTMLImageElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLImageElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLImageElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLImageElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLImageElementImpl, "construction_args")) {
            inline for (HTMLImageElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLImageElementImpl, "deinit") and @hasDecl(HTMLImageElementImpl, "deinitOwn")) @compileError("HTMLImageElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLImageElementImpl, "deinit")) return HTMLImageElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLImageElementImpl, "deinitOwn")) HTMLImageElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLImageElement")) {
            if (comptime @hasDecl(impls.HTMLImageElement, "installHooks")) impls.HTMLImageElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLImageElementImpl declares no call_constructor: HTMLImageElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLImageElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLImageElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLImageElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_alt(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_alt")) return try HTMLImageElementImpl.get_alt(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "alt" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_alt(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_alt")) return try HTMLImageElementImpl.set_alt(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "alt" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_src(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_src")) return try HTMLImageElementImpl.get_src(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "src", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_src(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_src")) return try HTMLImageElementImpl.set_src(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "src", .url = true }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_srcset(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_srcset")) return try HTMLImageElementImpl.get_srcset(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "srcset" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_srcset(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_srcset")) return try HTMLImageElementImpl.set_srcset(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "srcset" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_sizes(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_sizes")) return try HTMLImageElementImpl.get_sizes(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "sizes" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_sizes(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_sizes")) return try HTMLImageElementImpl.set_sizes(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "sizes" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_crossOrigin(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_crossOrigin) @compileError("HTMLImageElementImpl declares no get_crossOrigin: HTMLImageElement.crossOrigin is not implemented");
        return try HTMLImageElementImpl.get_crossOrigin(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_crossOrigin(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_crossOrigin) @compileError("HTMLImageElementImpl declares no set_crossOrigin: HTMLImageElement.crossOrigin is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLImageElementImpl.set_crossOrigin(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_useMap(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_useMap")) return try HTMLImageElementImpl.get_useMap(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "usemap" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_useMap(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_useMap")) return try HTMLImageElementImpl.set_useMap(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "usemap" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_isMap(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_isMap")) return try HTMLImageElementImpl.get_isMap(instance);
        return try reflection.get(bool, instance, .{ .name = "ismap" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_isMap(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_isMap")) return try HTMLImageElementImpl.set_isMap(instance, value);
        try reflection.set(bool, instance, .{ .name = "ismap" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_controls(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_controls")) return try HTMLImageElementImpl.get_controls(instance);
        return try reflection.get(bool, instance, .{ .name = "controls" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_controls(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_controls")) return try HTMLImageElementImpl.set_controls(instance, value);
        try reflection.set(bool, instance, .{ .name = "controls" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_width(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_width) @compileError("HTMLImageElementImpl declares no get_width: HTMLImageElement.width is not implemented");
        return try HTMLImageElementImpl.get_width(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_width(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_width")) return try HTMLImageElementImpl.set_width(instance, value);
        try reflection.set(u32, instance, .{ .name = "width" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_height(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_height) @compileError("HTMLImageElementImpl declares no get_height: HTMLImageElement.height is not implemented");
        return try HTMLImageElementImpl.get_height(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_height(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_height")) return try HTMLImageElementImpl.set_height(instance, value);
        try reflection.set(u32, instance, .{ .name = "height" }, value);
    }

    pub fn get_naturalWidth(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_naturalWidth) @compileError("HTMLImageElementImpl declares no get_naturalWidth: HTMLImageElement.naturalWidth is not implemented");
        return try HTMLImageElementImpl.get_naturalWidth(instance);
    }

    pub fn get_naturalHeight(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_naturalHeight) @compileError("HTMLImageElementImpl declares no get_naturalHeight: HTMLImageElement.naturalHeight is not implemented");
        return try HTMLImageElementImpl.get_naturalHeight(instance);
    }

    pub fn get_complete(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_complete) @compileError("HTMLImageElementImpl declares no get_complete: HTMLImageElement.complete is not implemented");
        return try HTMLImageElementImpl.get_complete(instance);
    }

    pub fn get_currentSrc(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_currentSrc) @compileError("HTMLImageElementImpl declares no get_currentSrc: HTMLImageElement.currentSrc is not implemented");
        return try HTMLImageElementImpl.get_currentSrc(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_referrerPolicy) @compileError("HTMLImageElementImpl declares no get_referrerPolicy: HTMLImageElement.referrerPolicy is not implemented");
        return try HTMLImageElementImpl.get_referrerPolicy(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_referrerPolicy) @compileError("HTMLImageElementImpl declares no set_referrerPolicy: HTMLImageElement.referrerPolicy is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLImageElementImpl.set_referrerPolicy(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_decoding(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_decoding) @compileError("HTMLImageElementImpl declares no get_decoding: HTMLImageElement.decoding is not implemented");
        return try HTMLImageElementImpl.get_decoding(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_decoding(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_decoding) @compileError("HTMLImageElementImpl declares no set_decoding: HTMLImageElement.decoding is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLImageElementImpl.set_decoding(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_loading(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_loading) @compileError("HTMLImageElementImpl declares no get_loading: HTMLImageElement.loading is not implemented");
        return try HTMLImageElementImpl.get_loading(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_loading(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_loading) @compileError("HTMLImageElementImpl declares no set_loading: HTMLImageElement.loading is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLImageElementImpl.set_loading(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_fetchPriority(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_fetchPriority) @compileError("HTMLImageElementImpl declares no get_fetchPriority: HTMLImageElement.fetchPriority is not implemented");
        return try HTMLImageElementImpl.get_fetchPriority(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_fetchPriority(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_fetchPriority) @compileError("HTMLImageElementImpl declares no set_fetchPriority: HTMLImageElement.fetchPriority is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLImageElementImpl.set_fetchPriority(instance, value);
    }

    pub fn get_x(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_x) @compileError("HTMLImageElementImpl declares no get_x: HTMLImageElement.x is not implemented");
        return try HTMLImageElementImpl.get_x(instance);
    }

    pub fn get_y(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_y) @compileError("HTMLImageElementImpl declares no get_y: HTMLImageElement.y is not implemented");
        return try HTMLImageElementImpl.get_y(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_name")) return try HTMLImageElementImpl.get_name(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "name" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_name")) return try HTMLImageElementImpl.set_name(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "name" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_lowsrc(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_lowsrc")) return try HTMLImageElementImpl.get_lowsrc(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "lowsrc", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_lowsrc(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_lowsrc")) return try HTMLImageElementImpl.set_lowsrc(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "lowsrc", .url = true }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_align(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_align")) return try HTMLImageElementImpl.get_align(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "align" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_align(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_align")) return try HTMLImageElementImpl.set_align(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "align" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_hspace(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_hspace")) return try HTMLImageElementImpl.get_hspace(instance);
        return try reflection.get(u32, instance, .{ .name = "hspace" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_hspace(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_hspace")) return try HTMLImageElementImpl.set_hspace(instance, value);
        try reflection.set(u32, instance, .{ .name = "hspace" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_vspace(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_vspace")) return try HTMLImageElementImpl.get_vspace(instance);
        return try reflection.get(u32, instance, .{ .name = "vspace" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_vspace(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_vspace")) return try HTMLImageElementImpl.set_vspace(instance, value);
        try reflection.set(u32, instance, .{ .name = "vspace" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_longDesc(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_longDesc")) return try HTMLImageElementImpl.get_longDesc(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "longdesc", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_longDesc(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_longDesc")) return try HTMLImageElementImpl.set_longDesc(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "longdesc", .url = true }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_border(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLImageElementImpl, "get_border")) return try HTMLImageElementImpl.get_border(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "border" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_border(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLImageElementImpl, "set_border")) return try HTMLImageElementImpl.set_border(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "border" }, value);
    }

    pub fn call_decode(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_decode) @compileError("HTMLImageElementImpl declares no call_decode: HTMLImageElement.decode is not implemented");
        return try HTMLImageElementImpl.call_decode(instance);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_border", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_decode",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_alt",
        "set_src",
        "set_srcset",
        "set_sizes",
        "set_crossOrigin",
        "set_useMap",
        "set_isMap",
        "set_controls",
        "set_width",
        "set_height",
        "set_referrerPolicy",
        "set_decoding",
        "set_loading",
        "set_fetchPriority",
        "set_name",
        "set_lowsrc",
        "set_align",
        "set_hspace",
        "set_vspace",
        "set_longDesc",
        "set_border",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_alt = true,
        .set_alt = true,
        .get_src = true,
        .set_src = true,
        .get_srcset = true,
        .set_srcset = true,
        .get_sizes = true,
        .set_sizes = true,
        .get_crossOrigin = @hasDecl(HTMLImageElementImpl, "get_crossOrigin"),
        .set_crossOrigin = @hasDecl(HTMLImageElementImpl, "set_crossOrigin"),
        .get_useMap = true,
        .set_useMap = true,
        .get_isMap = true,
        .set_isMap = true,
        .get_controls = true,
        .set_controls = true,
        .get_width = @hasDecl(HTMLImageElementImpl, "get_width"),
        .set_width = true,
        .get_height = @hasDecl(HTMLImageElementImpl, "get_height"),
        .set_height = true,
        .get_naturalWidth = @hasDecl(HTMLImageElementImpl, "get_naturalWidth"),
        .get_naturalHeight = @hasDecl(HTMLImageElementImpl, "get_naturalHeight"),
        .get_complete = @hasDecl(HTMLImageElementImpl, "get_complete"),
        .get_currentSrc = @hasDecl(HTMLImageElementImpl, "get_currentSrc"),
        .get_referrerPolicy = @hasDecl(HTMLImageElementImpl, "get_referrerPolicy"),
        .set_referrerPolicy = @hasDecl(HTMLImageElementImpl, "set_referrerPolicy"),
        .get_decoding = @hasDecl(HTMLImageElementImpl, "get_decoding"),
        .set_decoding = @hasDecl(HTMLImageElementImpl, "set_decoding"),
        .get_loading = @hasDecl(HTMLImageElementImpl, "get_loading"),
        .set_loading = @hasDecl(HTMLImageElementImpl, "set_loading"),
        .get_fetchPriority = @hasDecl(HTMLImageElementImpl, "get_fetchPriority"),
        .set_fetchPriority = @hasDecl(HTMLImageElementImpl, "set_fetchPriority"),
        .get_x = false, // HTMLImageElementImpl.get_x is a NotImplemented stub
        .get_y = false, // HTMLImageElementImpl.get_y is a NotImplemented stub
        .get_name = true,
        .set_name = true,
        .get_lowsrc = true,
        .set_lowsrc = true,
        .get_align = true,
        .set_align = true,
        .get_hspace = true,
        .set_hspace = true,
        .get_vspace = true,
        .set_vspace = true,
        .get_longDesc = true,
        .set_longDesc = true,
        .get_border = true,
        .set_border = true,
        .call_decode = @hasDecl(HTMLImageElementImpl, "call_decode"),
        .call_constructor = @hasDecl(HTMLImageElementImpl, "call_constructor"),
    };
};
