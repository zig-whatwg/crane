//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLMarqueeElementImpl = @import("impls").HTMLMarqueeElement;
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

pub const HTMLMarqueeElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLMarqueeElement";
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
        pub const properties = webidl.exposure.attributes("HTMLMarqueeElement", implemented, .{
            .{ "behavior", "get_behavior", "set_behavior" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
            .{ "direction", "get_direction", "set_direction" },
            .{ "height", "get_height", "set_height" },
            .{ "hspace", "get_hspace", "set_hspace" },
            .{ "loop", "get_loop", "set_loop" },
            .{ "scrollAmount", "get_scrollAmount", "set_scrollAmount" },
            .{ "scrollDelay", "get_scrollDelay", "set_scrollDelay" },
            .{ "trueSpeed", "get_trueSpeed", "set_trueSpeed" },
            .{ "vspace", "get_vspace", "set_vspace" },
            .{ "width", "get_width", "set_width" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "start", "call_start", 0 },
            .{ "stop", "call_stop", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "start",
            "stop",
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
        pub const eager_properties = webidl.exposure.attributes("HTMLMarqueeElement", implemented, .{
            .{ "behavior", "get_behavior", "set_behavior" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
            .{ "direction", "get_direction", "set_direction" },
            .{ "height", "get_height", "set_height" },
            .{ "hspace", "get_hspace", "set_hspace" },
            .{ "loop", "get_loop", "set_loop" },
            .{ "scrollAmount", "get_scrollAmount", "set_scrollAmount" },
            .{ "scrollDelay", "get_scrollDelay", "set_scrollDelay" },
            .{ "trueSpeed", "get_trueSpeed", "set_trueSpeed" },
            .{ "vspace", "get_vspace", "set_vspace" },
            .{ "width", "get_width", "set_width" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLMarqueeElement", implemented, .{});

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
            _internal: ?*HTMLMarqueeElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_behavior = if (implemented.get_behavior) &get_behavior else null,
        .get_bgColor = if (implemented.get_bgColor) &get_bgColor else null,
        .get_direction = if (implemented.get_direction) &get_direction else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_hspace = if (implemented.get_hspace) &get_hspace else null,
        .get_loop = if (implemented.get_loop) &get_loop else null,
        .get_scrollAmount = if (implemented.get_scrollAmount) &get_scrollAmount else null,
        .get_scrollDelay = if (implemented.get_scrollDelay) &get_scrollDelay else null,
        .get_trueSpeed = if (implemented.get_trueSpeed) &get_trueSpeed else null,
        .get_vspace = if (implemented.get_vspace) &get_vspace else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_behavior = if (implemented.set_behavior) &set_behavior else null,
        .set_bgColor = if (implemented.set_bgColor) &set_bgColor else null,
        .set_direction = if (implemented.set_direction) &set_direction else null,
        .set_height = if (implemented.set_height) &set_height else null,
        .set_hspace = if (implemented.set_hspace) &set_hspace else null,
        .set_loop = if (implemented.set_loop) &set_loop else null,
        .set_scrollAmount = if (implemented.set_scrollAmount) &set_scrollAmount else null,
        .set_scrollDelay = if (implemented.set_scrollDelay) &set_scrollDelay else null,
        .set_trueSpeed = if (implemented.set_trueSpeed) &set_trueSpeed else null,
        .set_vspace = if (implemented.set_vspace) &set_vspace else null,
        .set_width = if (implemented.set_width) &set_width else null,

        .call_start = if (implemented.call_start) &call_start else null,
        .call_stop = if (implemented.call_stop) &call_stop else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLMarqueeElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "init") and @hasDecl(HTMLMarqueeElementImpl, "initOwn")) @compileError("HTMLMarqueeElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "init")) return HTMLMarqueeElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLMarqueeElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "construction_args")) {
            inline for (HTMLMarqueeElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "deinit") and @hasDecl(HTMLMarqueeElementImpl, "deinitOwn")) @compileError("HTMLMarqueeElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "deinit")) return HTMLMarqueeElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "deinitOwn")) HTMLMarqueeElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLMarqueeElement")) {
            if (comptime @hasDecl(impls.HTMLMarqueeElement, "installHooks")) impls.HTMLMarqueeElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLMarqueeElementImpl declares no call_constructor: HTMLMarqueeElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLMarqueeElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLMarqueeElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLMarqueeElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_behavior(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_behavior")) return try HTMLMarqueeElementImpl.get_behavior(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "behavior" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_behavior(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_behavior")) return try HTMLMarqueeElementImpl.set_behavior(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "behavior" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_bgColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_bgColor")) return try HTMLMarqueeElementImpl.get_bgColor(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "bgcolor" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_bgColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_bgColor")) return try HTMLMarqueeElementImpl.set_bgColor(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "bgcolor" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_direction(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_direction")) return try HTMLMarqueeElementImpl.get_direction(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "direction" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_direction(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_direction")) return try HTMLMarqueeElementImpl.set_direction(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "direction" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_height(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_height")) return try HTMLMarqueeElementImpl.get_height(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "height" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_height(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_height")) return try HTMLMarqueeElementImpl.set_height(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "height" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_hspace(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_hspace")) return try HTMLMarqueeElementImpl.get_hspace(instance);
        return try reflection.get(u32, instance, .{ .name = "hspace" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_hspace(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_hspace")) return try HTMLMarqueeElementImpl.set_hspace(instance, value);
        try reflection.set(u32, instance, .{ .name = "hspace" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_loop(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_loop) @compileError("HTMLMarqueeElementImpl declares no get_loop: HTMLMarqueeElement.loop is not implemented");
        return try HTMLMarqueeElementImpl.get_loop(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_loop(instance: *runtime.Instance, value: i32) anyerror!void {
        if (comptime !implemented.set_loop) @compileError("HTMLMarqueeElementImpl declares no set_loop: HTMLMarqueeElement.loop is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMarqueeElementImpl.set_loop(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=6]
    pub fn get_scrollAmount(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_scrollAmount")) return try HTMLMarqueeElementImpl.get_scrollAmount(instance);
        return try reflection.get(u32, instance, .{ .name = "scrollamount", .default = 6 });
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=6]
    pub fn set_scrollAmount(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_scrollAmount")) return try HTMLMarqueeElementImpl.set_scrollAmount(instance, value);
        try reflection.set(u32, instance, .{ .name = "scrollamount", .default = 6 }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=85]
    pub fn get_scrollDelay(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_scrollDelay")) return try HTMLMarqueeElementImpl.get_scrollDelay(instance);
        return try reflection.get(u32, instance, .{ .name = "scrolldelay", .default = 85 });
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=85]
    pub fn set_scrollDelay(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_scrollDelay")) return try HTMLMarqueeElementImpl.set_scrollDelay(instance, value);
        try reflection.set(u32, instance, .{ .name = "scrolldelay", .default = 85 }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_trueSpeed(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_trueSpeed")) return try HTMLMarqueeElementImpl.get_trueSpeed(instance);
        return try reflection.get(bool, instance, .{ .name = "truespeed" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_trueSpeed(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_trueSpeed")) return try HTMLMarqueeElementImpl.set_trueSpeed(instance, value);
        try reflection.set(bool, instance, .{ .name = "truespeed" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_vspace(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_vspace")) return try HTMLMarqueeElementImpl.get_vspace(instance);
        return try reflection.get(u32, instance, .{ .name = "vspace" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_vspace(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_vspace")) return try HTMLMarqueeElementImpl.set_vspace(instance, value);
        try reflection.set(u32, instance, .{ .name = "vspace" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_width(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLMarqueeElementImpl, "get_width")) return try HTMLMarqueeElementImpl.get_width(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "width" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_width(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMarqueeElementImpl, "set_width")) return try HTMLMarqueeElementImpl.set_width(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "width" }, value);
    }

    pub fn call_start(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_start) @compileError("HTMLMarqueeElementImpl declares no call_start: HTMLMarqueeElement.start is not implemented");
        return try HTMLMarqueeElementImpl.call_start(instance);
    }

    pub fn call_stop(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stop) @compileError("HTMLMarqueeElementImpl declares no call_stop: HTMLMarqueeElement.stop is not implemented");
        return try HTMLMarqueeElementImpl.call_stop(instance);
    }

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_behavior",
        "set_bgColor",
        "set_direction",
        "set_height",
        "set_hspace",
        "set_loop",
        "set_scrollAmount",
        "set_scrollDelay",
        "set_trueSpeed",
        "set_vspace",
        "set_width",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_behavior = true,
        .set_behavior = true,
        .get_bgColor = true,
        .set_bgColor = true,
        .get_direction = true,
        .set_direction = true,
        .get_height = true,
        .set_height = true,
        .get_hspace = true,
        .set_hspace = true,
        .get_loop = @hasDecl(HTMLMarqueeElementImpl, "get_loop"),
        .set_loop = @hasDecl(HTMLMarqueeElementImpl, "set_loop"),
        .get_scrollAmount = true,
        .set_scrollAmount = true,
        .get_scrollDelay = true,
        .set_scrollDelay = true,
        .get_trueSpeed = true,
        .set_trueSpeed = true,
        .get_vspace = true,
        .set_vspace = true,
        .get_width = true,
        .set_width = true,
        .call_start = false, // HTMLMarqueeElementImpl.call_start is a NotImplemented stub
        .call_stop = false, // HTMLMarqueeElementImpl.call_stop is a NotImplemented stub
        .call_constructor = @hasDecl(HTMLMarqueeElementImpl, "call_constructor"),
    };
};
