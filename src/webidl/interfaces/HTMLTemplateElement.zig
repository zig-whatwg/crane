//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLTemplateElementImpl = @import("impls").HTMLTemplateElement;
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
const DocumentFragment = @import("interfaces").DocumentFragment;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const EditContext = @import("interfaces").EditContext;
const ScrollResult = @import("dictionaries").ScrollResult;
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

pub const HTMLTemplateElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLTemplateElement";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "content", "get_content", null },
            .{ "htmlFor", "get_htmlFor", "set_htmlFor" },
            .{ "shadowRootMode", "get_shadowRootMode", "set_shadowRootMode" },
            .{ "shadowRootDelegatesFocus", "get_shadowRootDelegatesFocus", "set_shadowRootDelegatesFocus" },
            .{ "shadowRootSerializable", "get_shadowRootSerializable", "set_shadowRootSerializable" },
            .{ "shadowRootSlotAssignment", "get_shadowRootSlotAssignment", "set_shadowRootSlotAssignment" },
            .{ "shadowRootClonable", "get_shadowRootClonable", "set_shadowRootClonable" },
            .{ "shadowRootCustomElementRegistry", "get_shadowRootCustomElementRegistry", "set_shadowRootCustomElementRegistry" },
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{};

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
        pub const eager_properties = .{
            .{ "content", "get_content", null },
            .{ "htmlFor", "get_htmlFor", "set_htmlFor" },
            .{ "shadowRootMode", "get_shadowRootMode", "set_shadowRootMode" },
            .{ "shadowRootDelegatesFocus", "get_shadowRootDelegatesFocus", "set_shadowRootDelegatesFocus" },
            .{ "shadowRootSerializable", "get_shadowRootSerializable", "set_shadowRootSerializable" },
            .{ "shadowRootSlotAssignment", "get_shadowRootSlotAssignment", "set_shadowRootSlotAssignment" },
            .{ "shadowRootClonable", "get_shadowRootClonable", "set_shadowRootClonable" },
            .{ "shadowRootCustomElementRegistry", "get_shadowRootCustomElementRegistry", "set_shadowRootCustomElementRegistry" },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = true;
    };

    /// HTML 3.2.3 [HTMLConstructor]: the constructor's steps are HTML's "HTML
    /// element constructors" - the binding runs them with
    /// engine.HostHooks.htmlConstructor.
    pub const html_constructor = true;

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HTMLTemplateElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_content = &get_content,
        .get_htmlFor = &get_htmlFor,
        .get_shadowRootClonable = &get_shadowRootClonable,
        .get_shadowRootCustomElementRegistry = &get_shadowRootCustomElementRegistry,
        .get_shadowRootDelegatesFocus = &get_shadowRootDelegatesFocus,
        .get_shadowRootMode = &get_shadowRootMode,
        .get_shadowRootSerializable = &get_shadowRootSerializable,
        .get_shadowRootSlotAssignment = &get_shadowRootSlotAssignment,

        .set_htmlFor = &set_htmlFor,
        .set_shadowRootClonable = &set_shadowRootClonable,
        .set_shadowRootCustomElementRegistry = &set_shadowRootCustomElementRegistry,
        .set_shadowRootDelegatesFocus = &set_shadowRootDelegatesFocus,
        .set_shadowRootMode = &set_shadowRootMode,
        .set_shadowRootSerializable = &set_shadowRootSerializable,
        .set_shadowRootSlotAssignment = &set_shadowRootSlotAssignment,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLTemplateElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLTemplateElementImpl, "init") and @hasDecl(HTMLTemplateElementImpl, "initOwn")) @compileError("HTMLTemplateElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLTemplateElementImpl, "init")) return HTMLTemplateElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLTemplateElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLTemplateElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLTemplateElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLTemplateElementImpl, "construction_args")) {
            inline for (HTMLTemplateElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLTemplateElementImpl, "deinit") and @hasDecl(HTMLTemplateElementImpl, "deinitOwn")) @compileError("HTMLTemplateElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLTemplateElementImpl, "deinit")) return HTMLTemplateElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLTemplateElementImpl, "deinitOwn")) HTMLTemplateElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLTemplateElement")) {
            if (comptime @hasDecl(impls.HTMLTemplateElement, "installHooks")) impls.HTMLTemplateElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLTemplateElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLTemplateElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLTemplateElementImpl.call_constructor(ctx);
        }
    }

    pub fn get_content(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLTemplateElementImpl.get_content(instance);
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect="for"]
    pub fn get_htmlFor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTemplateElementImpl, "get_htmlFor")) return try HTMLTemplateElementImpl.get_htmlFor(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "for" });
    }

    /// Extended attributes: [CEReactions], [Reflect="for"]
    pub fn set_htmlFor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTemplateElementImpl, "set_htmlFor")) return try HTMLTemplateElementImpl.set_htmlFor(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "for" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_shadowRootMode(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLTemplateElementImpl.get_shadowRootMode(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_shadowRootMode(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLTemplateElementImpl.set_shadowRootMode(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_shadowRootDelegatesFocus(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLTemplateElementImpl, "get_shadowRootDelegatesFocus")) return try HTMLTemplateElementImpl.get_shadowRootDelegatesFocus(instance);
        return try reflection.get(bool, instance, .{ .name = "shadowrootdelegatesfocus" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_shadowRootDelegatesFocus(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTemplateElementImpl, "set_shadowRootDelegatesFocus")) return try HTMLTemplateElementImpl.set_shadowRootDelegatesFocus(instance, value);
        try reflection.set(bool, instance, .{ .name = "shadowrootdelegatesfocus" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_shadowRootSerializable(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLTemplateElementImpl, "get_shadowRootSerializable")) return try HTMLTemplateElementImpl.get_shadowRootSerializable(instance);
        return try reflection.get(bool, instance, .{ .name = "shadowrootserializable" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_shadowRootSerializable(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTemplateElementImpl, "set_shadowRootSerializable")) return try HTMLTemplateElementImpl.set_shadowRootSerializable(instance, value);
        try reflection.set(bool, instance, .{ .name = "shadowrootserializable" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_shadowRootSlotAssignment(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLTemplateElementImpl.get_shadowRootSlotAssignment(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_shadowRootSlotAssignment(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLTemplateElementImpl.set_shadowRootSlotAssignment(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_shadowRootClonable(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLTemplateElementImpl, "get_shadowRootClonable")) return try HTMLTemplateElementImpl.get_shadowRootClonable(instance);
        return try reflection.get(bool, instance, .{ .name = "shadowrootclonable" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_shadowRootClonable(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTemplateElementImpl, "set_shadowRootClonable")) return try HTMLTemplateElementImpl.set_shadowRootClonable(instance, value);
        try reflection.set(bool, instance, .{ .name = "shadowrootclonable" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_shadowRootCustomElementRegistry(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTemplateElementImpl, "get_shadowRootCustomElementRegistry")) return try HTMLTemplateElementImpl.get_shadowRootCustomElementRegistry(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "shadowrootcustomelementregistry" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_shadowRootCustomElementRegistry(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTemplateElementImpl, "set_shadowRootCustomElementRegistry")) return try HTMLTemplateElementImpl.set_shadowRootCustomElementRegistry(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "shadowrootcustomelementregistry" }, value);
    }

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_htmlFor",
        "set_shadowRootMode",
        "set_shadowRootDelegatesFocus",
        "set_shadowRootSerializable",
        "set_shadowRootSlotAssignment",
        "set_shadowRootClonable",
        "set_shadowRootCustomElementRegistry",
    };
};
