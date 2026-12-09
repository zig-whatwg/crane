//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLObjectElementImpl = @import("impls").HTMLObjectElement;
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
const ValidityState = @import("interfaces").ValidityState;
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
const HTMLFormElement = @import("interfaces").HTMLFormElement;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const UnrestrictedDoubleOrKeyframeAnimationOptions = @import("typedefs").UnrestrictedDoubleOrKeyframeAnimationOptions;
const WindowProxy = @import("typedefs").WindowProxy;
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

pub const HTMLObjectElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLObjectElement";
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
        pub const properties = webidl.exposure.attributes("HTMLObjectElement", implemented, .{
            .{ "data", "get_data", "set_data" },
            .{ "type", "get_type", "set_type" },
            .{ "name", "get_name", "set_name" },
            .{ "form", "get_form", null },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "contentDocument", "get_contentDocument", null },
            .{ "contentWindow", "get_contentWindow", null },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "align", "get_align", "set_align" },
            .{ "archive", "get_archive", "set_archive" },
            .{ "code", "get_code", "set_code" },
            .{ "declare", "get_declare", "set_declare" },
            .{ "hspace", "get_hspace", "set_hspace" },
            .{ "standby", "get_standby", "set_standby" },
            .{ "vspace", "get_vspace", "set_vspace" },
            .{ "codeBase", "get_codeBase", "set_codeBase" },
            .{ "codeType", "get_codeType", "set_codeType" },
            .{ "useMap", "get_useMap", "set_useMap" },
            .{ "border", "get_border", "set_border" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getSVGDocument", "call_getSVGDocument", 0 },
            .{ "checkValidity", "call_checkValidity", 0 },
            .{ "reportValidity", "call_reportValidity", 0 },
            .{ "setCustomValidity", "call_setCustomValidity", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getSVGDocument",
            "checkValidity",
            "reportValidity",
            "setCustomValidity",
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
        pub const eager_properties = webidl.exposure.attributes("HTMLObjectElement", implemented, .{
            .{ "data", "get_data", "set_data" },
            .{ "type", "get_type", "set_type" },
            .{ "name", "get_name", "set_name" },
            .{ "form", "get_form", null },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "contentDocument", "get_contentDocument", null },
            .{ "contentWindow", "get_contentWindow", null },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "align", "get_align", "set_align" },
            .{ "archive", "get_archive", "set_archive" },
            .{ "code", "get_code", "set_code" },
            .{ "declare", "get_declare", "set_declare" },
            .{ "hspace", "get_hspace", "set_hspace" },
            .{ "standby", "get_standby", "set_standby" },
            .{ "vspace", "get_vspace", "set_vspace" },
            .{ "codeBase", "get_codeBase", "set_codeBase" },
            .{ "codeType", "get_codeType", "set_codeType" },
            .{ "useMap", "get_useMap", "set_useMap" },
            .{ "border", "get_border", "set_border" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLObjectElement", implemented, .{});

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
            _internal: ?*HTMLObjectElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_align = if (implemented.get_align) &get_align else null,
        .get_archive = if (implemented.get_archive) &get_archive else null,
        .get_border = if (implemented.get_border) &get_border else null,
        .get_code = if (implemented.get_code) &get_code else null,
        .get_codeBase = if (implemented.get_codeBase) &get_codeBase else null,
        .get_codeType = if (implemented.get_codeType) &get_codeType else null,
        .get_contentDocument = if (implemented.get_contentDocument) &get_contentDocument else null,
        .get_contentWindow = if (implemented.get_contentWindow) &get_contentWindow else null,
        .get_data = if (implemented.get_data) &get_data else null,
        .get_declare = if (implemented.get_declare) &get_declare else null,
        .get_form = if (implemented.get_form) &get_form else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_hspace = if (implemented.get_hspace) &get_hspace else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_standby = if (implemented.get_standby) &get_standby else null,
        .get_type = if (implemented.get_type) &get_type else null,
        .get_useMap = if (implemented.get_useMap) &get_useMap else null,
        .get_validationMessage = if (implemented.get_validationMessage) &get_validationMessage else null,
        .get_validity = if (implemented.get_validity) &get_validity else null,
        .get_vspace = if (implemented.get_vspace) &get_vspace else null,
        .get_width = if (implemented.get_width) &get_width else null,
        .get_willValidate = if (implemented.get_willValidate) &get_willValidate else null,

        .set_align = if (implemented.set_align) &set_align else null,
        .set_archive = if (implemented.set_archive) &set_archive else null,
        .set_border = if (implemented.set_border) &set_border else null,
        .set_code = if (implemented.set_code) &set_code else null,
        .set_codeBase = if (implemented.set_codeBase) &set_codeBase else null,
        .set_codeType = if (implemented.set_codeType) &set_codeType else null,
        .set_data = if (implemented.set_data) &set_data else null,
        .set_declare = if (implemented.set_declare) &set_declare else null,
        .set_height = if (implemented.set_height) &set_height else null,
        .set_hspace = if (implemented.set_hspace) &set_hspace else null,
        .set_name = if (implemented.set_name) &set_name else null,
        .set_standby = if (implemented.set_standby) &set_standby else null,
        .set_type = if (implemented.set_type) &set_type else null,
        .set_useMap = if (implemented.set_useMap) &set_useMap else null,
        .set_vspace = if (implemented.set_vspace) &set_vspace else null,
        .set_width = if (implemented.set_width) &set_width else null,

        .call_checkValidity = if (implemented.call_checkValidity) &call_checkValidity else null,
        .call_getSVGDocument = if (implemented.call_getSVGDocument) &call_getSVGDocument else null,
        .call_reportValidity = if (implemented.call_reportValidity) &call_reportValidity else null,
        .call_setCustomValidity = if (implemented.call_setCustomValidity) &call_setCustomValidity else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLObjectElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLObjectElementImpl, "init") and @hasDecl(HTMLObjectElementImpl, "initOwn")) @compileError("HTMLObjectElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLObjectElementImpl, "init")) return HTMLObjectElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLObjectElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLObjectElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLObjectElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLObjectElementImpl, "construction_args")) {
            inline for (HTMLObjectElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLObjectElementImpl, "deinit") and @hasDecl(HTMLObjectElementImpl, "deinitOwn")) @compileError("HTMLObjectElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLObjectElementImpl, "deinit")) return HTMLObjectElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLObjectElementImpl, "deinitOwn")) HTMLObjectElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLObjectElement")) {
            if (comptime @hasDecl(impls.HTMLObjectElement, "installHooks")) impls.HTMLObjectElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLObjectElementImpl declares no call_constructor: HTMLObjectElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLObjectElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLObjectElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLObjectElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_data(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_data")) return try HTMLObjectElementImpl.get_data(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "data", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_data(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_data")) return try HTMLObjectElementImpl.set_data(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "data", .url = true }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_type")) return try HTMLObjectElementImpl.get_type(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "type" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_type(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_type")) return try HTMLObjectElementImpl.set_type(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "type" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_name")) return try HTMLObjectElementImpl.get_name(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "name" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_name")) return try HTMLObjectElementImpl.set_name(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "name" }, value);
    }

    pub fn get_form(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_form) @compileError("HTMLObjectElementImpl declares no get_form: HTMLObjectElement.form is not implemented");
        return try HTMLObjectElementImpl.get_form(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_width(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_width")) return try HTMLObjectElementImpl.get_width(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "width" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_width(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_width")) return try HTMLObjectElementImpl.set_width(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "width" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_height(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_height")) return try HTMLObjectElementImpl.get_height(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "height" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_height(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_height")) return try HTMLObjectElementImpl.set_height(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "height" }, value);
    }

    pub fn get_contentDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_contentDocument) @compileError("HTMLObjectElementImpl declares no get_contentDocument: HTMLObjectElement.contentDocument is not implemented");
        return try HTMLObjectElementImpl.get_contentDocument(instance);
    }

    pub fn get_contentWindow(instance: *runtime.Instance) anyerror!?WindowProxy {
        if (comptime !implemented.get_contentWindow) @compileError("HTMLObjectElementImpl declares no get_contentWindow: HTMLObjectElement.contentWindow is not implemented");
        return try HTMLObjectElementImpl.get_contentWindow(instance);
    }

    pub fn get_willValidate(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_willValidate) @compileError("HTMLObjectElementImpl declares no get_willValidate: HTMLObjectElement.willValidate is not implemented");
        return try HTMLObjectElementImpl.get_willValidate(instance);
    }

    pub fn get_validity(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_validity) @compileError("HTMLObjectElementImpl declares no get_validity: HTMLObjectElement.validity is not implemented");
        return try HTMLObjectElementImpl.get_validity(instance);
    }

    pub fn get_validationMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_validationMessage) @compileError("HTMLObjectElementImpl declares no get_validationMessage: HTMLObjectElement.validationMessage is not implemented");
        return try HTMLObjectElementImpl.get_validationMessage(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_align(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_align")) return try HTMLObjectElementImpl.get_align(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "align" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_align(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_align")) return try HTMLObjectElementImpl.set_align(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "align" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_archive(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_archive")) return try HTMLObjectElementImpl.get_archive(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "archive" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_archive(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_archive")) return try HTMLObjectElementImpl.set_archive(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "archive" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_code(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_code")) return try HTMLObjectElementImpl.get_code(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "code" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_code(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_code")) return try HTMLObjectElementImpl.set_code(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "code" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_declare(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_declare")) return try HTMLObjectElementImpl.get_declare(instance);
        return try reflection.get(bool, instance, .{ .name = "declare" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_declare(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_declare")) return try HTMLObjectElementImpl.set_declare(instance, value);
        try reflection.set(bool, instance, .{ .name = "declare" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_hspace(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_hspace")) return try HTMLObjectElementImpl.get_hspace(instance);
        return try reflection.get(u32, instance, .{ .name = "hspace" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_hspace(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_hspace")) return try HTMLObjectElementImpl.set_hspace(instance, value);
        try reflection.set(u32, instance, .{ .name = "hspace" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_standby(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_standby")) return try HTMLObjectElementImpl.get_standby(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "standby" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_standby(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_standby")) return try HTMLObjectElementImpl.set_standby(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "standby" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_vspace(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_vspace")) return try HTMLObjectElementImpl.get_vspace(instance);
        return try reflection.get(u32, instance, .{ .name = "vspace" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_vspace(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_vspace")) return try HTMLObjectElementImpl.set_vspace(instance, value);
        try reflection.set(u32, instance, .{ .name = "vspace" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_codeBase(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_codeBase")) return try HTMLObjectElementImpl.get_codeBase(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "codebase", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_codeBase(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_codeBase")) return try HTMLObjectElementImpl.set_codeBase(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "codebase", .url = true }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_codeType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_codeType")) return try HTMLObjectElementImpl.get_codeType(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "codetype" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_codeType(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_codeType")) return try HTMLObjectElementImpl.set_codeType(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "codetype" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_useMap(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_useMap")) return try HTMLObjectElementImpl.get_useMap(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "usemap" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_useMap(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_useMap")) return try HTMLObjectElementImpl.set_useMap(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "usemap" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_border(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLObjectElementImpl, "get_border")) return try HTMLObjectElementImpl.get_border(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "border" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_border(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLObjectElementImpl, "set_border")) return try HTMLObjectElementImpl.set_border(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "border" }, value);
    }

    pub fn call_setCustomValidity(instance: *runtime.Instance, @"error": runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_setCustomValidity) @compileError("HTMLObjectElementImpl declares no call_setCustomValidity: HTMLObjectElement.setCustomValidity is not implemented");

        return try HTMLObjectElementImpl.call_setCustomValidity(instance, @"error");
    }

    pub fn call_reportValidity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_reportValidity) @compileError("HTMLObjectElementImpl declares no call_reportValidity: HTMLObjectElement.reportValidity is not implemented");
        return try HTMLObjectElementImpl.call_reportValidity(instance);
    }

    pub fn call_getSVGDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getSVGDocument) @compileError("HTMLObjectElementImpl declares no call_getSVGDocument: HTMLObjectElement.getSVGDocument is not implemented");
        return try HTMLObjectElementImpl.call_getSVGDocument(instance);
    }

    pub fn call_checkValidity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_checkValidity) @compileError("HTMLObjectElementImpl declares no call_checkValidity: HTMLObjectElement.checkValidity is not implemented");
        return try HTMLObjectElementImpl.call_checkValidity(instance);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_border", 0b1 },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_data",
        "set_type",
        "set_name",
        "set_width",
        "set_height",
        "set_align",
        "set_archive",
        "set_code",
        "set_declare",
        "set_hspace",
        "set_standby",
        "set_vspace",
        "set_codeBase",
        "set_codeType",
        "set_useMap",
        "set_border",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_data = true,
        .set_data = true,
        .get_type = true,
        .set_type = true,
        .get_name = true,
        .set_name = true,
        .get_form = @hasDecl(HTMLObjectElementImpl, "get_form"),
        .get_width = true,
        .set_width = true,
        .get_height = true,
        .set_height = true,
        .get_contentDocument = @hasDecl(HTMLObjectElementImpl, "get_contentDocument"),
        .get_contentWindow = @hasDecl(HTMLObjectElementImpl, "get_contentWindow"),
        .get_willValidate = @hasDecl(HTMLObjectElementImpl, "get_willValidate"),
        .get_validity = @hasDecl(HTMLObjectElementImpl, "get_validity"),
        .get_validationMessage = @hasDecl(HTMLObjectElementImpl, "get_validationMessage"),
        .get_align = true,
        .set_align = true,
        .get_archive = true,
        .set_archive = true,
        .get_code = true,
        .set_code = true,
        .get_declare = true,
        .set_declare = true,
        .get_hspace = true,
        .set_hspace = true,
        .get_standby = true,
        .set_standby = true,
        .get_vspace = true,
        .set_vspace = true,
        .get_codeBase = true,
        .set_codeBase = true,
        .get_codeType = true,
        .set_codeType = true,
        .get_useMap = true,
        .set_useMap = true,
        .get_border = true,
        .set_border = true,
        .call_setCustomValidity = @hasDecl(HTMLObjectElementImpl, "call_setCustomValidity"),
        .call_reportValidity = @hasDecl(HTMLObjectElementImpl, "call_reportValidity"),
        .call_getSVGDocument = @hasDecl(HTMLObjectElementImpl, "call_getSVGDocument"),
        .call_checkValidity = @hasDecl(HTMLObjectElementImpl, "call_checkValidity"),
        .call_constructor = @hasDecl(HTMLObjectElementImpl, "call_constructor"),
    };
};
