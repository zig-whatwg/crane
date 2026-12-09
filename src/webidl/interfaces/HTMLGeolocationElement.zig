//! Generated from: geolocation-element.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLGeolocationElementImpl = @import("impls").HTMLGeolocationElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
const ActivationBlockersMixin = @import("mixins").ActivationBlockersMixin;
const PowerfulFeatureObserver = @import("mixins").PowerfulFeatureObserver;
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
const ActivationBlockersMixinBlockerReason = @import("enums").ActivationBlockersMixinBlockerReason;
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
const GeolocationPositionError = @import("interfaces").GeolocationPositionError;
const GeolocationPosition = @import("interfaces").GeolocationPosition;
const PermissionState = @import("enums").PermissionState;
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

pub const HTMLGeolocationElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLGeolocationElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{
            ActivationBlockersMixin,
            PowerfulFeatureObserver,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLGeolocationElement", implemented, .{
            .{ "position", "get_position", null },
            .{ "error", "get_error", null },
            .{ "autolocate", "get_autolocate", "set_autolocate" },
            .{ "watch", "get_watch", "set_watch" },
            .{ "onlocation", "get_onlocation", "set_onlocation" },
            .{ "isValid", "get_isValid", null },
            .{ "invalidReason", "get_invalidReason", null },
            .{ "onvalidationstatuschange", "get_onvalidationstatuschange", "set_onvalidationstatuschange" },
            .{ "initialPermissionStatus", "get_initialPermissionStatus", null },
            .{ "permissionStatus", "get_permissionStatus", null },
            .{ "onpromptaction", "get_onpromptaction", "set_onpromptaction" },
            .{ "onpromptdismiss", "get_onpromptdismiss", "set_onpromptdismiss" },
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
        pub const eager_properties = webidl.exposure.attributes("HTMLGeolocationElement", implemented, .{
            .{ "position", "get_position", null },
            .{ "error", "get_error", null },
            .{ "autolocate", "get_autolocate", "set_autolocate" },
            .{ "watch", "get_watch", "set_watch" },
            .{ "onlocation", "get_onlocation", "set_onlocation" },
            .{ "isValid", "get_isValid", null },
            .{ "invalidReason", "get_invalidReason", null },
            .{ "onvalidationstatuschange", "get_onvalidationstatuschange", "set_onvalidationstatuschange" },
            .{ "initialPermissionStatus", "get_initialPermissionStatus", null },
            .{ "permissionStatus", "get_permissionStatus", null },
            .{ "onpromptaction", "get_onpromptaction", "set_onpromptaction" },
            .{ "onpromptdismiss", "get_onpromptdismiss", "set_onpromptdismiss" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLGeolocationElement", implemented, .{});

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
            _internal: ?*HTMLGeolocationElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_autolocate = if (implemented.get_autolocate) &get_autolocate else null,
        .get_error = if (implemented.get_error) &get_error else null,
        .get_initialPermissionStatus = if (implemented.get_initialPermissionStatus) &get_initialPermissionStatus else null,
        .get_invalidReason = if (implemented.get_invalidReason) &get_invalidReason else null,
        .get_isValid = if (implemented.get_isValid) &get_isValid else null,
        .get_onlocation = if (implemented.get_onlocation) &get_onlocation else null,
        .get_onpromptaction = if (implemented.get_onpromptaction) &get_onpromptaction else null,
        .get_onpromptdismiss = if (implemented.get_onpromptdismiss) &get_onpromptdismiss else null,
        .get_onvalidationstatuschange = if (implemented.get_onvalidationstatuschange) &get_onvalidationstatuschange else null,
        .get_permissionStatus = if (implemented.get_permissionStatus) &get_permissionStatus else null,
        .get_position = if (implemented.get_position) &get_position else null,
        .get_watch = if (implemented.get_watch) &get_watch else null,

        .set_autolocate = if (implemented.set_autolocate) &set_autolocate else null,
        .set_onlocation = if (implemented.set_onlocation) &set_onlocation else null,
        .set_onpromptaction = if (implemented.set_onpromptaction) &set_onpromptaction else null,
        .set_onpromptdismiss = if (implemented.set_onpromptdismiss) &set_onpromptdismiss else null,
        .set_onvalidationstatuschange = if (implemented.set_onvalidationstatuschange) &set_onvalidationstatuschange else null,
        .set_watch = if (implemented.set_watch) &set_watch else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLGeolocationElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "init") and @hasDecl(HTMLGeolocationElementImpl, "initOwn")) @compileError("HTMLGeolocationElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "init")) return HTMLGeolocationElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLGeolocationElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "construction_args")) {
            inline for (HTMLGeolocationElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "deinit") and @hasDecl(HTMLGeolocationElementImpl, "deinitOwn")) @compileError("HTMLGeolocationElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "deinit")) return HTMLGeolocationElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "deinitOwn")) HTMLGeolocationElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLGeolocationElement")) {
            if (comptime @hasDecl(impls.HTMLGeolocationElement, "installHooks")) impls.HTMLGeolocationElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLGeolocationElementImpl declares no call_constructor: HTMLGeolocationElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLGeolocationElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLGeolocationElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLGeolocationElementImpl.call_constructor(ctx);
        }
    }

    pub fn get_position(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_position) @compileError("HTMLGeolocationElementImpl declares no get_position: HTMLGeolocationElement.position is not implemented");
        return try HTMLGeolocationElementImpl.get_position(instance);
    }

    pub fn get_error(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_error) @compileError("HTMLGeolocationElementImpl declares no get_error: HTMLGeolocationElement.error is not implemented");
        return try HTMLGeolocationElementImpl.get_error(instance);
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_autolocate(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "get_autolocate")) return try HTMLGeolocationElementImpl.get_autolocate(instance);
        return try reflection.get(bool, instance, .{ .name = "autolocate" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_autolocate(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLGeolocationElementImpl, "set_autolocate")) return try HTMLGeolocationElementImpl.set_autolocate(instance, value);
        try reflection.set(bool, instance, .{ .name = "autolocate" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_watch(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "get_watch")) return try HTMLGeolocationElementImpl.get_watch(instance);
        return try reflection.get(bool, instance, .{ .name = "watch" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_watch(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLGeolocationElementImpl, "set_watch")) return try HTMLGeolocationElementImpl.set_watch(instance, value);
        try reflection.set(bool, instance, .{ .name = "watch" }, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onlocation(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "get_onlocation")) return try HTMLGeolocationElementImpl.get_onlocation(instance);
        return event_handlers.value(EventHandler, instance, "onlocation");
    }

    pub fn set_onlocation(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(HTMLGeolocationElementImpl, "set_onlocation")) return try HTMLGeolocationElementImpl.set_onlocation(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onlocation", value);
    }

    pub const get_isValid = mixins.ActivationBlockersMixin.get_isValid;

    pub const get_invalidReason = mixins.ActivationBlockersMixin.get_invalidReason;

    pub const get_onvalidationstatuschange = mixins.ActivationBlockersMixin.get_onvalidationstatuschange;
    pub const set_onvalidationstatuschange = mixins.ActivationBlockersMixin.set_onvalidationstatuschange;

    pub const get_initialPermissionStatus = mixins.PowerfulFeatureObserver.get_initialPermissionStatus;

    pub const get_permissionStatus = mixins.PowerfulFeatureObserver.get_permissionStatus;

    pub const get_onpromptaction = mixins.PowerfulFeatureObserver.get_onpromptaction;
    pub const set_onpromptaction = mixins.PowerfulFeatureObserver.set_onpromptaction;

    pub const get_onpromptdismiss = mixins.PowerfulFeatureObserver.get_onpromptdismiss;
    pub const set_onpromptdismiss = mixins.PowerfulFeatureObserver.set_onpromptdismiss;

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onlocation", "set_onvalidationstatuschange", "set_onpromptaction", "set_onpromptdismiss" };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_autolocate",
        "set_watch",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_position = @hasDecl(HTMLGeolocationElementImpl, "get_position"),
        .get_error = @hasDecl(HTMLGeolocationElementImpl, "get_error"),
        .get_autolocate = true,
        .set_autolocate = true,
        .get_watch = true,
        .set_watch = true,
        .get_onlocation = true,
        .set_onlocation = true,
        .get_isValid = mixins.ActivationBlockersMixin.implemented.get_isValid,
        .get_invalidReason = mixins.ActivationBlockersMixin.implemented.get_invalidReason,
        .get_onvalidationstatuschange = mixins.ActivationBlockersMixin.implemented.get_onvalidationstatuschange,
        .set_onvalidationstatuschange = mixins.ActivationBlockersMixin.implemented.set_onvalidationstatuschange,
        .get_initialPermissionStatus = mixins.PowerfulFeatureObserver.implemented.get_initialPermissionStatus,
        .get_permissionStatus = mixins.PowerfulFeatureObserver.implemented.get_permissionStatus,
        .get_onpromptaction = mixins.PowerfulFeatureObserver.implemented.get_onpromptaction,
        .set_onpromptaction = mixins.PowerfulFeatureObserver.implemented.set_onpromptaction,
        .get_onpromptdismiss = mixins.PowerfulFeatureObserver.implemented.get_onpromptdismiss,
        .set_onpromptdismiss = mixins.PowerfulFeatureObserver.implemented.set_onpromptdismiss,
        .call_constructor = @hasDecl(HTMLGeolocationElementImpl, "call_constructor"),
    };
};
