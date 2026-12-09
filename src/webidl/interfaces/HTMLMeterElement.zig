//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLMeterElementImpl = @import("impls").HTMLMeterElement;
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
const NodeList = @import("interfaces").NodeList;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const FullscreenOptions = @import("dictionaries").FullscreenOptions;
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const HTMLMeterElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLMeterElement";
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
        pub const properties = webidl.exposure.attributes("HTMLMeterElement", implemented, .{
            .{ "value", "get_value", "set_value" },
            .{ "min", "get_min", "set_min" },
            .{ "max", "get_max", "set_max" },
            .{ "low", "get_low", "set_low" },
            .{ "high", "get_high", "set_high" },
            .{ "optimum", "get_optimum", "set_optimum" },
            .{ "labels", "get_labels", null },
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
        pub const eager_properties = webidl.exposure.attributes("HTMLMeterElement", implemented, .{
            .{ "value", "get_value", "set_value" },
            .{ "min", "get_min", "set_min" },
            .{ "max", "get_max", "set_max" },
            .{ "low", "get_low", "set_low" },
            .{ "high", "get_high", "set_high" },
            .{ "optimum", "get_optimum", "set_optimum" },
            .{ "labels", "get_labels", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLMeterElement", implemented, .{});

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
            _internal: ?*HTMLMeterElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_high = if (implemented.get_high) &get_high else null,
        .get_labels = if (implemented.get_labels) &get_labels else null,
        .get_low = if (implemented.get_low) &get_low else null,
        .get_max = if (implemented.get_max) &get_max else null,
        .get_min = if (implemented.get_min) &get_min else null,
        .get_optimum = if (implemented.get_optimum) &get_optimum else null,
        .get_value = if (implemented.get_value) &get_value else null,

        .set_high = if (implemented.set_high) &set_high else null,
        .set_low = if (implemented.set_low) &set_low else null,
        .set_max = if (implemented.set_max) &set_max else null,
        .set_min = if (implemented.set_min) &set_min else null,
        .set_optimum = if (implemented.set_optimum) &set_optimum else null,
        .set_value = if (implemented.set_value) &set_value else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLMeterElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLMeterElementImpl, "init") and @hasDecl(HTMLMeterElementImpl, "initOwn")) @compileError("HTMLMeterElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLMeterElementImpl, "init")) return HTMLMeterElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLMeterElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLMeterElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLMeterElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLMeterElementImpl, "construction_args")) {
            inline for (HTMLMeterElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLMeterElementImpl, "deinit") and @hasDecl(HTMLMeterElementImpl, "deinitOwn")) @compileError("HTMLMeterElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLMeterElementImpl, "deinit")) return HTMLMeterElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLMeterElementImpl, "deinitOwn")) HTMLMeterElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLMeterElement")) {
            if (comptime @hasDecl(impls.HTMLMeterElement, "installHooks")) impls.HTMLMeterElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLMeterElementImpl declares no call_constructor: HTMLMeterElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLMeterElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLMeterElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLMeterElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_value(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_value) @compileError("HTMLMeterElementImpl declares no get_value: HTMLMeterElement.value is not implemented");
        return try HTMLMeterElementImpl.get_value(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_value(instance: *runtime.Instance, value: f64) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMeterElementImpl, "set_value")) return try HTMLMeterElementImpl.set_value(instance, value);
        try reflection.set(f64, instance, .{ .name = "value" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_min(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_min) @compileError("HTMLMeterElementImpl declares no get_min: HTMLMeterElement.min is not implemented");
        return try HTMLMeterElementImpl.get_min(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_min(instance: *runtime.Instance, value: f64) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMeterElementImpl, "set_min")) return try HTMLMeterElementImpl.set_min(instance, value);
        try reflection.set(f64, instance, .{ .name = "min" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_max(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_max) @compileError("HTMLMeterElementImpl declares no get_max: HTMLMeterElement.max is not implemented");
        return try HTMLMeterElementImpl.get_max(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_max(instance: *runtime.Instance, value: f64) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMeterElementImpl, "set_max")) return try HTMLMeterElementImpl.set_max(instance, value);
        try reflection.set(f64, instance, .{ .name = "max" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_low(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_low) @compileError("HTMLMeterElementImpl declares no get_low: HTMLMeterElement.low is not implemented");
        return try HTMLMeterElementImpl.get_low(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_low(instance: *runtime.Instance, value: f64) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMeterElementImpl, "set_low")) return try HTMLMeterElementImpl.set_low(instance, value);
        try reflection.set(f64, instance, .{ .name = "low" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_high(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_high) @compileError("HTMLMeterElementImpl declares no get_high: HTMLMeterElement.high is not implemented");
        return try HTMLMeterElementImpl.get_high(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_high(instance: *runtime.Instance, value: f64) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMeterElementImpl, "set_high")) return try HTMLMeterElementImpl.set_high(instance, value);
        try reflection.set(f64, instance, .{ .name = "high" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_optimum(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_optimum) @compileError("HTMLMeterElementImpl declares no get_optimum: HTMLMeterElement.optimum is not implemented");
        return try HTMLMeterElementImpl.get_optimum(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_optimum(instance: *runtime.Instance, value: f64) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMeterElementImpl, "set_optimum")) return try HTMLMeterElementImpl.set_optimum(instance, value);
        try reflection.set(f64, instance, .{ .name = "optimum" }, value);
    }

    pub fn get_labels(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_labels) @compileError("HTMLMeterElementImpl declares no get_labels: HTMLMeterElement.labels is not implemented");
        return try HTMLMeterElementImpl.get_labels(instance);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_value", 0b1 },
        .{ "set_min", 0b1 },
        .{ "set_max", 0b1 },
        .{ "set_low", 0b1 },
        .{ "set_high", 0b1 },
        .{ "set_optimum", 0b1 },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_value",
        "set_min",
        "set_max",
        "set_low",
        "set_high",
        "set_optimum",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_value = @hasDecl(HTMLMeterElementImpl, "get_value"),
        .set_value = true,
        .get_min = @hasDecl(HTMLMeterElementImpl, "get_min"),
        .set_min = true,
        .get_max = @hasDecl(HTMLMeterElementImpl, "get_max"),
        .set_max = true,
        .get_low = @hasDecl(HTMLMeterElementImpl, "get_low"),
        .set_low = true,
        .get_high = @hasDecl(HTMLMeterElementImpl, "get_high"),
        .set_high = true,
        .get_optimum = @hasDecl(HTMLMeterElementImpl, "get_optimum"),
        .set_optimum = true,
        .get_labels = @hasDecl(HTMLMeterElementImpl, "get_labels"),
        .call_constructor = @hasDecl(HTMLMeterElementImpl, "call_constructor"),
    };
};
